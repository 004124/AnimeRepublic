import Foundation
import Network

private struct MP4SampleInfo {
    let offset: Int64
    let size: Int
    let dts: Int64
    let pts: Int64
    let dur: Int
    let sync: Bool
}

private struct MP4TrackInfo {
    let timescale: Int
    let isVideo: Bool
    var samples: [MP4SampleInfo]
    var vps: Data = Data()
    var sps: Data = Data()
    var pps: [Data] = []
    var srIdx: Int = 4
    var channels: Int = 2
}

private struct MP4SegmentPlan {
    let video: Range<Int>
    let audio: Range<Int>
    let startDts: Int64
    let startAudioDts: Int64
    let duration: Double
}

/// 把远程 HEVC MP4（含无扩展名 / 伪装 .png 的小红书 CDN）解析 moov + 分片样本表，
/// 本地转封装成 fMP4 HLS 给 AVPlayer，绕过部分 iOS 设备直接播放 HEVC-in-MP4 失败的问题。
final class MP4RemuxHLSServer {
    private let remoteURL: URL
    private let headers: [String: String]
    private let videoTrack: MP4TrackInfo
    private let audioTrack: MP4TrackInfo?
    private let params: RemuxParams
    private let segments: [MP4SegmentPlan]
    private let playlistText: String
    private let queue = DispatchQueue(label: "com.comiccity.mp4remux.http")
    private let workQueue = DispatchQueue(label: "com.comiccity.mp4remux.work")
    private var listener: NWListener?
    private(set) var port: UInt16 = 0
    private var initData: Data?
    private var segCache: [Int: Data] = [:]
    private var cacheOrder: [Int] = []
    private var stopped = false

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    var localPlaylistURL: URL {
        URL(string: "http://127.0.0.1:\(port)/index.m3u8")!
    }

    private init(remoteURL: URL, headers: [String: String], video: MP4TrackInfo,
                 audio: MP4TrackInfo?, params: RemuxParams, segments: [MP4SegmentPlan]) {
        self.remoteURL = remoteURL
        self.headers = headers
        self.videoTrack = video
        self.audioTrack = audio
        self.params = params
        self.segments = segments
        let maxDur = segments.map { $0.duration }.max() ?? 5
        let target = max(1, Int(ceil(maxDur)))
        var lines = [
            "#EXTM3U",
            "#EXT-X-VERSION:7",
            "#EXT-X-TARGETDURATION:\(target)",
            "#EXT-X-MEDIA-SEQUENCE:0",
            "#EXT-X-PLAYLIST-TYPE:VOD",
            "#EXT-X-INDEPENDENT-SEGMENTS",
            "#EXT-X-MAP:URI=\"init.mp4\""
        ]
        for (i, s) in segments.enumerated() {
            lines.append(String(format: "#EXTINF:%.6f,", s.duration))
            lines.append("seg\(i).m4s")
        }
        lines.append("#EXT-X-ENDLIST")
        self.playlistText = lines.joined(separator: "\n") + "\n"
    }

    static func start(remoteURL: URL, userAgent: String, referer: String? = nil) async throws -> MP4RemuxHLSServer {
        var headers: [String: String] = ["User-Agent": userAgent.isEmpty ? AnimeAPI.ua : userAgent, "Accept": "*/*"]
        if let referer, !referer.isEmpty { headers["Referer"] = referer }

        // 1. 扫描顶层 box 找到 moov（正常在文件头，也兼容 moov 在文件尾）
        var moovData: Data?
        var scanOffset: Int64 = 0
        for _ in 0..<12 {
            let chunk = try await fetchRange(remoteURL, headers: headers, start: scanOffset, end: scanOffset + 65535)
            let bytes = [UInt8](chunk)
            var p = 0
            var nextOffset: Int64? = nil
            while p + 8 <= bytes.count {
                guard let header = readBoxHeader(bytes, p) else { break }
                let boxStart = scanOffset + Int64(p)
                if header.type == "moov" {
                    if p + header.size <= bytes.count {
                        moovData = Data(bytes[p..<(p + header.size)])
                    } else {
                        moovData = try await fetchRange(remoteURL, headers: headers,
                                                        start: boxStart, end: boxStart + Int64(header.size) - 1)
                    }
                    break
                }
                if p + header.size <= bytes.count {
                    p += header.size
                } else {
                    nextOffset = boxStart + Int64(header.size)
                    break
                }
            }
            if moovData != nil { break }
            if let nextOffset { scanOffset = nextOffset } else { break }
        }
        guard let moov = moovData else { throw AnimeError.message("MP4 中未找到 moov") }

        // 2. 解析音视频轨道与 hvcC / esds
        let parsed = try parseMoov(moov)
        guard let video = parsed.video, !video.samples.isEmpty else {
            throw AnimeError.message("MP4 中没有 HEVC 视频轨")
        }
        let audio = parsed.audio
        let params = RemuxParams(vps: video.vps, sps: video.sps, pps: video.pps,
                                 spsInfo: parsed.spsInfo, srIdx: parsed.srIdx, channels: parsed.channels)

        // 3. 按关键帧切分 HLS 分片（约 4~8 秒一片）
        let segments = buildSegments(video: video, audio: audio, audioRate: parsed.sampleRate)
        guard !segments.isEmpty else { throw AnimeError.message("MP4 分片失败") }
        let server = MP4RemuxHLSServer(remoteURL: remoteURL, headers: headers, video: video,
                                       audio: audio, params: params, segments: segments)
        try server.startListener()
        return server
    }

    private func startListener() throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let l = try NWListener(using: parameters, on: .any)
        let sem = DispatchSemaphore(value: 0)
        l.stateUpdateHandler = { state in
            if case .ready = state { sem.signal() }
        }
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        l.start(queue: queue)
        _ = sem.wait(timeout: .now() + 5)
        guard let p = l.port?.rawValue else {
            l.cancel()
            throw AnimeError.message("MP4 本地转封装服务启动失败")
        }
        listener = l
        port = p
    }

    func stop() {
        stopped = true
        listener?.cancel()
        listener = nil
        segCache.removeAll()
        cacheOrder.removeAll()
        initData = nil
    }

    // MARK: HTTP

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        receive(conn, buffer: Data())
    }

    private func receive(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            if let range = buf.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buf.subdata(in: 0..<range.lowerBound), as: UTF8.self)
                self.workQueue.async { self.handle(head: head, conn: conn) }
            } else if error == nil && !isComplete && buf.count < 65536 {
                self.receive(conn, buffer: buf)
            } else {
                conn.cancel()
            }
        }
    }

    private func handle(head: String, conn: NWConnection) {
        let lines = head.components(separatedBy: "\r\n")
        guard let first = lines.first else { conn.cancel(); return }
        let parts = first.components(separatedBy: " ")
        guard parts.count >= 2 else { conn.cancel(); return }
        let path = parts[1].components(separatedBy: "?").first ?? parts[1]
        var rangeHeader: String?
        for l in lines.dropFirst() {
            if let r = l.range(of: ":") {
                if l[..<r.lowerBound].lowercased() == "range" {
                    rangeHeader = l[r.upperBound...].trimmingCharacters(in: .whitespaces)
                }
            }
        }
        do {
            if path == "/index.m3u8" {
                respond(conn, type: "application/vnd.apple.mpegurl", body: Data(playlistText.utf8), range: nil)
            } else if path == "/init.mp4" {
                let data = try ensureInit()
                respond(conn, type: "video/mp4", body: data, range: rangeHeader)
            } else if path.hasPrefix("/seg"), path.hasSuffix(".m4s"),
                      let idx = Int(path.dropFirst(4).dropLast(4)), segments.indices.contains(idx) {
                let data = try ensureSegment(idx)
                respond(conn, type: "video/iso.segment", body: data, range: rangeHeader)
            } else {
                respondStatus(conn, status: "404 Not Found")
            }
        } catch {
            respondStatus(conn, status: "500 Internal Server Error")
        }
    }

    // MARK: 数据

    private func ensureInit() throws -> Data {
        if let initData { return initData }
        let data = TSRemuxer.buildInit(params)
        initData = data
        return data
    }

    private func ensureSegment(_ idx: Int) throws -> Data {
        if let hit = segCache[idx] { return hit }
        let plan = segments[idx]
        let videoSlice = videoTrack.samples[plan.video]
        let audioSlice: ArraySlice<MP4SampleInfo>
        if let audio = audioTrack, !plan.audio.isEmpty {
            audioSlice = audio.samples[plan.audio]
        } else {
            audioSlice = [MP4SampleInfo]()[...]
        }
        let vData = try fetchSamples(videoSlice)
        let aData = try fetchSamples(audioSlice)
        var vSamples: [TSRemuxer.VideoSample] = []
        for (info, data) in zip(videoSlice, vData) {
            let cto = Int32(clamping: info.pts - info.dts)
            vSamples.append(TSRemuxer.VideoSample(data: data, dts: info.dts, pts: info.pts,
                                                  dur: info.dur, cto: cto, sync: info.sync))
        }
        var aSamples: [RemuxAudioSample] = []
        for (info, data) in zip(audioSlice, aData) {
            aSamples.append(RemuxAudioSample(data: data, dur: info.dur))
        }
        let segment = TSRemuxer.buildSegment(video: vSamples, audio: aSamples,
                                             videoTfdt: plan.startDts,
                                             audioTfdt: plan.startAudioDts,
                                             seq: idx + 1)
        storeCache(idx, segment)
        return segment
    }

    private func fetchSamples(_ samples: ArraySlice<MP4SampleInfo>) throws -> [Data] {
        guard let first = samples.first, let last = samples.max(by: { $0.offset + Int64($0.size) < $1.offset + Int64($1.size) }) else {
            return []
        }
        let minOff = samples.map { $0.offset }.min() ?? first.offset
        let maxEnd = samples.map { $0.offset + Int64($0.size) }.max() ?? (last.offset + Int64(last.size))
        let span = maxEnd - minOff
        if span > 0 && span <= 32 * 1024 * 1024 {
            let blob = try fetchRangeSync(start: minOff, end: maxEnd - 1)
            var out: [Data] = []
            out.reserveCapacity(samples.count)
            let bytes = [UInt8](blob)
            for s in samples {
                let start = Int(s.offset - minOff)
                let end = start + s.size
                if start >= 0, end <= bytes.count {
                    out.append(Data(bytes[start..<end]))
                } else {
                    out.append(try fetchRangeSync(start: s.offset, end: s.offset + Int64(s.size) - 1))
                }
            }
            return out
        }
        var out: [Data] = []
        for s in samples {
            out.append(try fetchRangeSync(start: s.offset, end: s.offset + Int64(s.size) - 1))
        }
        return out
    }

    private func fetchRangeSync(start: Int64, end: Int64) throws -> Data {
        let sem = DispatchSemaphore(value: 0)
        var result: Data?
        let task = Self.session.dataTask(with: Self.rangeRequest(remoteURL, headers: headers, start: start, end: end)) { data, _, _ in
            result = data
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 40)
        guard let result, !result.isEmpty else { throw AnimeError.message("MP4 分片下载失败") }
        return result
    }

    private func storeCache(_ idx: Int, _ data: Data) {
        segCache[idx] = data
        cacheOrder.removeAll { $0 == idx }
        cacheOrder.append(idx)
        while cacheOrder.count > 6 {
            segCache.removeValue(forKey: cacheOrder.removeFirst())
        }
    }

    // MARK: 响应

    private func respond(_ conn: NWConnection, type: String, body: Data, range: String?) {
        var slice = body
        var status = "200 OK"
        var extra = ""
        if let range, range.lowercased().hasPrefix("bytes=") {
            let spec = range.dropFirst("bytes=".count).components(separatedBy: "-")
            var start = Int(spec.first ?? "") ?? 0
            var end = spec.count > 1 ? (Int(spec[1]) ?? (body.count - 1)) : (body.count - 1)
            if start < 0 { start = 0 }
            if end >= body.count { end = body.count - 1 }
            if start <= end, start < body.count, body.count > 0 {
                slice = body.subdata(in: start..<(end + 1))
                status = "206 Partial Content"
                extra = "Content-Range: bytes \(start)-\(end)/\(body.count)\r\n"
            }
        }
        let head = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(slice.count)\r\nCache-Control: no-cache\r\nAccept-Ranges: bytes\r\n\(extra)Connection: close\r\n\r\n"
        var out = Data(head.utf8)
        out.append(slice)
        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
    }

    private func respondStatus(_ conn: NWConnection, status: String) {
        let head = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(head.utf8), completion: .contentProcessed { _ in conn.cancel() })
    }

    // MARK: 远程读取

    private static func rangeRequest(_ url: URL, headers: [String: String], start: Int64, end: Int64) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 30
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
        return req
    }

    private static func fetchRange(_ url: URL, headers: [String: String], start: Int64, end: Int64) async throws -> Data {
        let req = rangeRequest(url, headers: headers, start: start, end: end)
        let (data, _) = try await session.data(for: req)
        return data
    }

    // MARK: moov 解析

    private struct BoxHeader {
        let type: String
        let size: Int
        let headerSize: Int
    }

    private static func readBoxHeader(_ b: [UInt8], _ p: Int) -> BoxHeader? {
        guard p + 8 <= b.count else { return nil }
        let size32 = readU32(b, p)
        let type = String(bytes: b[(p + 4)..<(p + 8)], encoding: .ascii) ?? ""
        if size32 == 1 {
            guard p + 16 <= b.count else { return nil }
            let size64 = readU64(b, p + 8)
            return BoxHeader(type: type, size: Int(size64), headerSize: 16)
        }
        if size32 == 0 { return BoxHeader(type: type, size: b.count - p, headerSize: 8) }
        return BoxHeader(type: type, size: Int(size32), headerSize: 8)
    }

    private struct ParsedMoov {
        var video: MP4TrackInfo?
        var audio: MP4TrackInfo?
        var spsInfo: HEVCSPSInfo
        var srIdx: Int
        var channels: Int
        var sampleRate: Int
    }

    private static func parseMoov(_ data: Data) throws -> ParsedMoov {
        let b = [UInt8](data)
        guard let moovHeader = readBoxHeader(b, 0), moovHeader.type == "moov" else {
            throw AnimeError.message("moov 数据无效")
        }
        let children = childBoxes(b, start: moovHeader.headerSize, end: b.count)
        var video: MP4TrackInfo?
        var audio: MP4TrackInfo?
        for trak in children where trak.type == "trak" {
            let track = try parseTrack(b, trak: trak)
            if track.isVideo { video = track } else { audio = track }
        }
        guard let v = video, !v.vps.isEmpty, !v.sps.isEmpty, !v.pps.isEmpty else {
            throw AnimeError.message("MP4 中没有 hvcC HEVC 配置")
        }
        guard let spsInfo = TSRemuxer.parseSPS(v.sps) else {
            throw AnimeError.message("MP4 HEVC SPS 解析失败")
        }
        let srIdx = audio?.srIdx ?? 4
        let channels = audio?.channels ?? 2
        let table = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350]
        let sr = (srIdx >= 0 && srIdx < table.count) ? table[srIdx] : 44100
        return ParsedMoov(video: v, audio: audio, spsInfo: spsInfo, srIdx: srIdx,
                          channels: channels, sampleRate: sr)
    }

    private struct Box {
        let type: String
        let start: Int
        let size: Int
        let headerSize: Int
        var payloadStart: Int { start + headerSize }
        var end: Int { start + size }
    }

    private static func childBoxes(_ b: [UInt8], start: Int, end: Int) -> [Box] {
        var out: [Box] = []
        var p = start
        while p + 8 <= end {
            guard let h = readBoxHeader(b, p), h.size >= h.headerSize, p + h.size <= end else { break }
            out.append(Box(type: h.type, start: p, size: h.size, headerSize: h.headerSize))
            p += h.size
        }
        return out
    }

    private static func child(_ children: [Box], _ type: String) -> Box? {
        children.first { $0.type == type }
    }

    private static func parseTrack(_ b: [UInt8], trak: Box) throws -> MP4TrackInfo {
        let trakChildren = childBoxes(b, start: trak.payloadStart, end: trak.end)
        guard let mdia = child(trakChildren, "mdia") else { throw AnimeError.message("MP4 trak 缺少 mdia") }
        let mdiaChildren = childBoxes(b, start: mdia.payloadStart, end: mdia.end)
        guard let mdhd = child(mdiaChildren, "mdhd"), let hdlr = child(mdiaChildren, "hdlr"),
              let minf = child(mdiaChildren, "minf") else { throw AnimeError.message("MP4 mdia 不完整") }
        let handlerStart = hdlr.payloadStart + 8
        guard handlerStart + 4 <= hdlr.end else { throw AnimeError.message("MP4 hdlr 无效") }
        let handler = String(bytes: b[handlerStart..<(handlerStart + 4)], encoding: .ascii) ?? ""
        let isVideo = handler == "vide"
        guard isVideo || handler == "soun" else { throw AnimeError.message("不支持的 MP4 轨道") }

        let mdhdP = mdhd.payloadStart
        let mdhdVersion = b[mdhdP]
        let timescale = mdhdVersion == 1 ? readU32(b, mdhdP + 20) : readU32(b, mdhdP + 12)
        guard timescale > 0 else { throw AnimeError.message("MP4 时间刻度无效") }

        let minfChildren = childBoxes(b, start: minf.payloadStart, end: minf.end)
        guard let stbl = child(minfChildren, "stbl") else { throw AnimeError.message("MP4 minf 缺少 stbl") }
        let stblChildren = childBoxes(b, start: stbl.payloadStart, end: stbl.end)
        guard let stsd = child(stblChildren, "stsd"),
              let stts = child(stblChildren, "stts"),
              let stsc = child(stblChildren, "stsc"),
              let stsz = child(stblChildren, "stsz") else { throw AnimeError.message("MP4 stbl 不完整") }
        let stco = child(stblChildren, "stco") ?? child(stblChildren, "co64")
        guard let stco else { throw AnimeError.message("MP4 缺少 stco/co64") }

        var result = MP4TrackInfo(timescale: timescale, isVideo: isVideo, samples: [])

        // stsd: 解析 hvc1 -> hvcC 或 mp4a -> esds
        let entryStart = stsd.payloadStart + 8
        guard entryStart + 8 <= stsd.end, let entryHeader = readBoxHeader(b, entryStart) else {
            throw AnimeError.message("MP4 stsd 无效")
        }
        let format = entryHeader.type
        if isVideo {
            guard format == "hvc1" || format == "hev1" else {
                throw AnimeError.message("MP4 视频不是 HEVC（\(format)）")
            }
            let childStart = entryStart + entryHeader.headerSize + 78
            let sampleChildren = childBoxes(b, start: childStart, end: entryStart + entryHeader.size)
            guard let hvcC = child(sampleChildren, "hvcC") else { throw AnimeError.message("MP4 缺少 hvcC") }
            let p = hvcC.payloadStart
            guard p + 23 <= hvcC.end else { throw AnimeError.message("hvcC 长度无效") }
            let numArrays = Int(b[p + 22])
            var q = p + 23
            var vps: Data?
            var sps: Data?
            var pps: [Data] = []
            for _ in 0..<numArrays {
                guard q + 3 <= hvcC.end else { break }
                let nalType = Int(b[q] & 0x3f)
                let count = Int(readU16(b, q + 1))
                q += 3
                for _ in 0..<count {
                    guard q + 2 <= hvcC.end else { break }
                    let len = Int(readU16(b, q))
                    q += 2
                    guard q + len <= hvcC.end else { break }
                    let nal = Data(b[q..<(q + len)])
                    q += len
                    if nalType == 32 { vps = nal }
                    else if nalType == 33 { sps = nal }
                    else if nalType == 34 { pps.append(nal) }
                }
            }
            guard let vps, let sps, !pps.isEmpty else { throw AnimeError.message("hvcC 参数不完整") }
            result.vps = vps
            result.sps = sps
            result.pps = pps
        } else {
            let childStart = entryStart + entryHeader.headerSize + 28
            let sampleChildren = childBoxes(b, start: childStart, end: entryStart + entryHeader.size)
            if let esds = child(sampleChildren, "esds"), esds.payloadStart + 4 <= esds.end {
                let descStart = esds.payloadStart + 4
                if let asc = findAACConfig(b, start: descStart, end: esds.end), asc.count >= 2 {
                    let a0 = Int(asc[0]), a1 = Int(asc[1])
                    let freqIdx = ((a0 & 7) << 1) | (a1 >> 7)
                    let ch = (a1 >> 3) & 0x0f
                    result.srIdx = min(max(freqIdx, 0), 12)
                    result.channels = ch > 0 ? ch : 2
                }
            }
        }

        // stsz
        let stszP = stsz.payloadStart
        let fixedSize = readU32(b, stszP + 4)
        let sampleCount = readU32(b, stszP + 8)
        var sizes: [Int] = []
        sizes.reserveCapacity(sampleCount)
        if fixedSize != 0 {
            sizes = [Int](repeating: Int(fixedSize), count: sampleCount)
        } else {
            var q = stszP + 12
            for _ in 0..<sampleCount {
                guard q + 4 <= stsz.end else { break }
                sizes.append(readU32(b, q))
                q += 4
            }
        }
        let n = min(sampleCount, sizes.count)

        // stts
        let sttsP = stts.payloadStart
        let sttsCount = readU32(b, sttsP + 4)
        var durations: [Int] = []
        durations.reserveCapacity(n)
        var q = sttsP + 8
        for _ in 0..<sttsCount {
            guard q + 8 <= stts.end else { break }
            let cnt = readU32(b, q)
            let delta = readU32(b, q + 4)
            q += 8
            if durations.count < n {
                let add = min(cnt, n - durations.count)
                if add > 0 { durations.append(contentsOf: [Int](repeating: delta, count: add)) }
            }
            if durations.count >= n { break }
        }
        while durations.count < n { durations.append(0) }

        // ctts
        var ctts: [Int] = [Int](repeating: 0, count: n)
        if let cttsBox = child(stblChildren, "ctts") {
            let version = b[cttsBox.payloadStart]
            let count = readU32(b, cttsBox.payloadStart + 4)
            var q = cttsBox.payloadStart + 8
            var idx = 0
            for _ in 0..<count {
                guard q + 8 <= cttsBox.end, idx < n else { break }
                let cnt = readU32(b, q)
                let off = version == 1 ? Int(Int32(bitPattern: UInt32(readU32(b, q + 4)))) : Int(readU32(b, q + 4))
                q += 8
                for _ in 0..<cnt where idx < n {
                    ctts[idx] = off
                    idx += 1
                }
            }
        }

        // stss
        var syncSet = Set<Int>()
        if let stss = child(stblChildren, "stss") {
            let cnt = readU32(b, stss.payloadStart + 4)
            var q = stss.payloadStart + 8
            for _ in 0..<cnt {
                guard q + 4 <= stss.end else { break }
                syncSet.insert(readU32(b, q))
                q += 4
            }
        }

        // stsc
        struct STSC { let first: Int; let perChunk: Int }
        var stscList: [STSC] = []
        let stscCount = readU32(b, stsc.payloadStart + 4)
        var qs = stsc.payloadStart + 8
        for _ in 0..<stscCount {
            guard qs + 12 <= stsc.end else { break }
            stscList.append(STSC(first: readU32(b, qs), perChunk: max(1, readU32(b, qs + 4))))
            qs += 12
        }
        guard !stscList.isEmpty else { throw AnimeError.message("MP4 stsc 为空") }

        // stco / co64
        var chunkOffsets: [Int64] = []
        if stco.type == "co64" {
            let cnt = readU32(b, stco.payloadStart + 4)
            var q = stco.payloadStart + 8
            for _ in 0..<cnt {
                guard q + 8 <= stco.end else { break }
                chunkOffsets.append(Int64(bitPattern: readU64(b, q)))
                q += 8
            }
        } else {
            let cnt = readU32(b, stco.payloadStart + 4)
            var q = stco.payloadStart + 8
            for _ in 0..<cnt {
                guard q + 4 <= stco.end else { break }
                chunkOffsets.append(Int64(readU32(b, q)))
                q += 4
            }
        }

        let audioTable = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350]
        let audioSr = isVideo ? 90000 : (audioTable[min(max(result.srIdx, 0), 12)])
        let dstScale = isVideo ? 90000 : audioSr

        var samples: [MP4SampleInfo] = []
        samples.reserveCapacity(n)
        var sampleIndex = 0
        var dts = 0
        var stscIdx = 0
        for chunk in 1...max(1, chunkOffsets.count) {
            guard sampleIndex < n, chunk <= chunkOffsets.count else { break }
            while stscIdx + 1 < stscList.count && stscList[stscIdx + 1].first <= chunk { stscIdx += 1 }
            let perChunk = stscList[stscIdx].perChunk
            var offset = chunkOffsets[chunk - 1]
            for _ in 0..<perChunk where sampleIndex < n {
                let size = sizes[sampleIndex]
                let dur = durations[sampleIndex]
                let cto = ctts[sampleIndex]
                let sync = isVideo ? (syncSet.isEmpty || syncSet.contains(sampleIndex + 1)) : true
                let dtsScaled = Int64((Double(dts) * Double(dstScale) / Double(timescale)).rounded())
                let ptsScaled = Int64((Double(dts + cto) * Double(dstScale) / Double(timescale)).rounded())
                let durScaled = max(1, Int((Double(dur) * Double(dstScale) / Double(timescale)).rounded()))
                samples.append(MP4SampleInfo(offset: offset, size: size, dts: dtsScaled,
                                             pts: ptsScaled, dur: durScaled, sync: sync))
                offset += Int64(size)
                dts += dur
                sampleIndex += 1
            }
        }
        result.samples = samples
        return result
    }

    private static func findAACConfig(_ b: [UInt8], start: Int, end: Int) -> [UInt8]? {
        var p = start
        while p + 2 <= end {
            let tag = b[p]
            p += 1
            var len = 0
            var bytesRead = 0
            while p < end && bytesRead < 4 {
                let x = b[p]
                p += 1
                len = (len << 7) | Int(x & 0x7f)
                bytesRead += 1
                if x & 0x80 == 0 { break }
            }
            let dEnd = min(end, p + len)
            if tag == 0x03 {
                var q = p
                if q + 3 <= dEnd {
                    let flags = b[q + 2]
                    q += 3
                    if flags & 0x80 != 0 { q += 2 }
                    if flags & 0x40 != 0, q < dEnd { q += 1 + Int(b[q]) }
                    if flags & 0x20 != 0 { q += 2 }
                    if let r = findAACConfig(b, start: q, end: dEnd) { return r }
                }
            } else if tag == 0x04 {
                if p + 13 <= dEnd, let r = findAACConfig(b, start: p + 13, end: dEnd) { return r }
            } else if tag == 0x05 {
                return Array(b[p..<dEnd])
            }
            p = dEnd
        }
        return nil
    }

    private static func buildSegments(video: MP4TrackInfo, audio: MP4TrackInfo?, audioRate: Int) -> [MP4SegmentPlan] {
        let vSamples = video.samples
        var starts: [Int] = []
        for i in 0..<vSamples.count where vSamples[i].sync { starts.append(i) }
        if starts.isEmpty { starts = [0] }
        if starts[0] != 0 { starts.insert(0, at: 0) }
        var plans: [MP4SegmentPlan] = []
        let aSamples = audio?.samples ?? []
        var audioCursor = 0
        var si = 0
        while si < starts.count {
            let startIdx = starts[si]
            let startDts = vSamples[startIdx].dts
            var nextSyncIdx = vSamples.count
            var sj = si + 1
            while sj < starts.count {
                let diff = Double(vSamples[starts[sj]].dts - startDts) / 90000.0
                if diff >= 4.0 {
                    nextSyncIdx = starts[sj]
                    break
                }
                sj += 1
            }
            let endIdx = nextSyncIdx
            let endDts: Int64
            if endIdx < vSamples.count {
                endDts = vSamples[endIdx].dts
            } else {
                let last = vSamples[vSamples.count - 1]
                endDts = last.dts + Int64(last.dur)
            }
            let startSec = Double(startDts) / 90000.0
            let endSec = max(startSec + 0.05, Double(endDts) / 90000.0)
            var aStart = audioCursor
            var aEnd = audioCursor
            if !aSamples.isEmpty {
                while audioCursor < aSamples.count,
                      Double(aSamples[audioCursor].dts) / Double(audioRate) < startSec - 0.02 {
                    audioCursor += 1
                }
                aStart = audioCursor
                while audioCursor < aSamples.count,
                      Double(aSamples[audioCursor].dts) / Double(audioRate) < endSec - 0.02 {
                    audioCursor += 1
                }
                aEnd = audioCursor
            }
            let startAudioDts = aStart < aSamples.count ? aSamples[aStart].dts : 0
            plans.append(MP4SegmentPlan(video: startIdx..<endIdx,
                                        audio: aStart..<aEnd,
                                        startDts: startDts,
                                        startAudioDts: startAudioDts,
                                        duration: max(0.1, endSec - startSec)))
            si = sj
            if endIdx >= vSamples.count { break }
        }
        return plans
    }

    private static func readU16(_ b: [UInt8], _ o: Int) -> Int {
        (Int(b[o]) << 8) | Int(b[o + 1])
    }

    private static func readU32(_ b: [UInt8], _ o: Int) -> Int {
        (Int(b[o]) << 24) | (Int(b[o + 1]) << 16) | (Int(b[o + 2]) << 8) | Int(b[o + 3])
    }

    private static func readU64(_ b: [UInt8], _ o: Int) -> UInt64 {
        var v: UInt64 = 0
        for i in 0..<8 { v = (v << 8) | UInt64(b[o + i]) }
        return v
    }
}
