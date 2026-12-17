import Foundation
import Network

/// 本地 HTTP 服务：把 HEVC-in-MPEG-TS 的 HLS 转封装成 fMP4 HLS 给 AVPlayer 播放。
/// 同时支持点播（固定分片）和直播（定时刷新上游 m3u8、动态追加新分片）。
final class RemuxHLSServer {
    private var entries: [Int: (url: URL, dur: Double)] = [:]
    private var urlToSeq: [String: Int] = [:]
    private var nextSeq = 0
    private var windowStart = 0
    private var targetDuration = 5
    private let userAgent: String
    private var playlistText: String
    private let isLive: Bool
    private let mediaPlaylistURL: URL
    private let queue = DispatchQueue(label: "com.comiccity.remux.http")
    private let workQueue = DispatchQueue(label: "com.comiccity.remux.work")
    private var listener: NWListener?
    private(set) var port: UInt16 = 0
    private var params: RemuxParams?
    private var initData: Data?
    private var segCache: [Int: Data] = [:]
    private var cacheOrder: [Int] = []
    private var stopped = false
    private var lastRefresh = Date.distantPast

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    var localPlaylistURL: URL {
        URL(string: "http://127.0.0.1:\(port)/index.m3u8")!
    }

    private init(entries: [(url: URL, dur: Double)], userAgent: String, playlistText: String,
                 isLive: Bool, mediaPlaylistURL: URL) {
        self.userAgent = userAgent
        self.playlistText = playlistText
        self.isLive = isLive
        self.mediaPlaylistURL = mediaPlaylistURL
        var map: [Int: (url: URL, dur: Double)] = [:]
        var urls: [String: Int] = [:]
        var maxDur = 0.0
        for (i, e) in entries.enumerated() {
            map[i] = e
            urls[e.url.absoluteString] = i
            maxDur = max(maxDur, e.dur)
        }
        self.entries = map
        self.urlToSeq = urls
        self.nextSeq = entries.count
        self.targetDuration = max(1, Int(ceil(maxDur)))
    }

    static func start(playlistURL: URL, userAgent: String) async throws -> RemuxHLSServer {
        var request = URLRequest(url: playlistURL)
        request.timeoutInterval = 15
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, firstResp) = try await session.data(for: request)
        var text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        // 302 重定向后必须以最终地址作为相对路径基准（否则 variant 会拼到 iptv 站点的域名下 404）
        var base = firstResp.url ?? playlistURL
        if text.contains("#EXT-X-STREAM-INF"), let variant = TSRemuxer.bestVariantURL(text, base: base) {
            var r2 = URLRequest(url: variant)
            r2.timeoutInterval = 15
            r2.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            let (d2, secondResp) = try await session.data(for: r2)
            text = String(data: d2, encoding: .utf8) ?? String(decoding: d2, as: UTF8.self)
            base = secondResp.url ?? variant
        }
        let entries = TSRemuxer.parsePlaylist(text, base: base)
        guard !entries.isEmpty else { throw AnimeError.message("无法解析 HLS 播放列表") }

        let live = !text.contains("#EXT-X-ENDLIST")
        var playlist = ""
        if !live {
            var maxDur = 0.0
            for e in entries { maxDur = max(maxDur, e.dur) }
            let target = max(1, Int(ceil(maxDur)))
            var lines: [String] = [
                "#EXTM3U",
                "#EXT-X-VERSION:7",
                "#EXT-X-TARGETDURATION:\(target)",
                "#EXT-X-MEDIA-SEQUENCE:0",
                "#EXT-X-PLAYLIST-TYPE:VOD",
                "#EXT-X-INDEPENDENT-SEGMENTS",
                "#EXT-X-MAP:URI=\"init.mp4\""
            ]
            for (i, e) in entries.enumerated() {
                lines.append(String(format: "#EXTINF:%.6f,", e.dur))
                lines.append("seg\(i).m4s")
            }
            lines.append("#EXT-X-ENDLIST")
            playlist = lines.joined(separator: "\n") + "\n"
        }

        let server = RemuxHLSServer(entries: entries, userAgent: userAgent, playlistText: playlist,
                                    isLive: live, mediaPlaylistURL: base)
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
        l.newConnectionHandler = { [weak self] conn in
            self?.accept(conn)
        }
        l.start(queue: queue)
        _ = sem.wait(timeout: .now() + 5)
        guard let p = l.port?.rawValue else {
            l.cancel()
            throw AnimeError.message("本地转封装服务启动失败")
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
        guard let requestLine = lines.first else { conn.cancel(); return }
        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 2 else { conn.cancel(); return }
        let path = parts[1].components(separatedBy: "?").first ?? parts[1]
        var rangeHeader: String?
        for l in lines.dropFirst() {
            if let r = l.range(of: ":") {
                let key = l[..<r.lowerBound].lowercased()
                let val = l[r.upperBound...].trimmingCharacters(in: .whitespaces)
                if key == "range" { rangeHeader = val }
            }
        }
        do {
            if path == "/index.m3u8" {
                let body = isLive ? livePlaylistText() : playlistText
                respond(conn, type: "application/vnd.apple.mpegurl", body: Data(body.utf8), range: nil)
            } else if path == "/init.mp4" {
                let data = try ensureInit()
                respond(conn, type: "video/mp4", body: data, range: rangeHeader)
            } else if path.hasPrefix("/seg"), path.hasSuffix(".m4s"),
                      let seq = Int(path.dropFirst(4).dropLast(4)), entries[seq] != nil {
                let data = try ensureSegment(seq)
                respond(conn, type: "video/iso.segment", body: data, range: rangeHeader)
            } else {
                respondStatus(conn, status: "404 Not Found", body: Data())
            }
        } catch {
            respondStatus(conn, status: "500 Internal Server Error", body: Data())
        }
    }

    // MARK: 直播播放列表刷新

    private func livePlaylistText() -> String {
        refreshLivePlaylistIfNeeded()
        var lines: [String] = [
            "#EXTM3U",
            "#EXT-X-VERSION:7",
            "#EXT-X-TARGETDURATION:\(targetDuration)",
            "#EXT-X-MEDIA-SEQUENCE:\(windowStart)",
            "#EXT-X-INDEPENDENT-SEGMENTS",
            "#EXT-X-MAP:URI=\"init.mp4\""
        ]
        let keys = entries.keys.filter { $0 >= windowStart }.sorted()
        for seq in keys {
            guard let e = entries[seq] else { continue }
            lines.append(String(format: "#EXTINF:%.6f,", e.dur))
            lines.append("seg\(seq).m4s")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func refreshLivePlaylistIfNeeded() {
        let now = Date()
        guard now.timeIntervalSince(lastRefresh) >= 1.2 else { return }
        lastRefresh = now
        guard let data = try? fetchSync(mediaPlaylistURL), !data.isEmpty else { return }
        let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        let parsed = TSRemuxer.parsePlaylist(text, base: mediaPlaylistURL)
        guard !parsed.isEmpty else { return }
        for e in parsed {
            let key = e.url.absoluteString
            if urlToSeq[key] == nil {
                let seq = nextSeq
                nextSeq += 1
                entries[seq] = e
                urlToSeq[key] = seq
                targetDuration = max(targetDuration, max(1, Int(ceil(e.dur))))
            }
        }
        // 只暴露最近约 60 个分片，防止直播播放列表无限增长
        if nextSeq - windowStart > 60 {
            windowStart = nextSeq - 60
        }
        if windowStart > 6 {
            let cutoff = windowStart - 6
            for key in entries.keys.filter({ $0 < cutoff }) {
                entries.removeValue(forKey: key)
                segCache.removeValue(forKey: key)
            }
            cacheOrder.removeAll { $0 < cutoff }
        }
    }

    // MARK: 数据

    private func fetchSync(_ url: URL) throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let sem = DispatchSemaphore(value: 0)
        var result: Data?
        let task = Self.session.dataTask(with: request) { data, _, _ in
            result = data
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 25)
        guard let result else { throw AnimeError.message("分片下载失败") }
        return result
    }

    private func remuxSegment(_ seq: Int, _ entry: (url: URL, dur: Double)) throws -> RemuxResult {
        let ts = try fetchSync(entry.url)
        return try TSRemuxer.remux(ts: ts, segDur: entry.dur, seq: seq + 1)
    }

    private func ensureParams() throws -> RemuxParams {
        if let params { return params }
        let keys = entries.keys.sorted().prefix(6)
        for seq in keys {
            guard let entry = entries[seq] else { continue }
            do {
                let res = try remuxSegment(seq, entry)
                if let p = res.params {
                    params = p
                    storeCache(seq, res.segment)
                    return p
                }
            } catch {
                continue
            }
        }
        throw AnimeError.message("无法从 TS 流中提取 HEVC 参数")
    }

    private func ensureInit() throws -> Data {
        if let initData { return initData }
        let p = try ensureParams()
        let data = TSRemuxer.buildInit(p)
        initData = data
        return data
    }

    private func ensureSegment(_ seq: Int) throws -> Data {
        if let cached = segCache[seq] { return cached }
        guard let entry = entries[seq] else { throw AnimeError.message("分片不存在") }
        let res = try remuxSegment(seq, entry)
        if params == nil, let p = res.params { params = p }
        storeCache(seq, res.segment)
        return res.segment
    }

    private func storeCache(_ idx: Int, _ data: Data) {
        segCache[idx] = data
        cacheOrder.removeAll { $0 == idx }
        cacheOrder.append(idx)
        while cacheOrder.count > 8 {
            let old = cacheOrder.removeFirst()
            segCache.removeValue(forKey: old)
        }
    }

    // MARK: 响应

    private func respond(_ conn: NWConnection, type: String, body: Data, range: String?) {
        var slice = body
        var status = "200 OK"
        var extra = ""
        if let range, range.lowercased().hasPrefix("bytes=") {
            let spec = range.dropFirst("bytes=".count)
            let comps = spec.components(separatedBy: "-")
            var start = Int(comps.first ?? "") ?? 0
            var end = comps.count > 1 ? (Int(comps[1]) ?? (body.count - 1)) : (body.count - 1)
            if start < 0 { start = 0 }
            if end >= body.count { end = body.count - 1 }
            if start <= end && start < body.count && body.count > 0 {
                slice = body.subdata(in: start..<(end + 1))
                status = "206 Partial Content"
                extra = "Content-Range: bytes \(start)-\(end)/\(body.count)\r\n"
            }
        }
        let head = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(slice.count)\r\nCache-Control: no-cache\r\nAccept-Ranges: bytes\r\n\(extra)Connection: close\r\n\r\n"
        var out = Data(head.utf8)
        out.append(slice)
        send(conn, out)
    }

    private func respondStatus(_ conn: NWConnection, status: String, body: Data) {
        let head = "HTTP/1.1 \(status)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        var out = Data(head.utf8)
        out.append(body)
        send(conn, out)
    }

    private func send(_ conn: NWConnection, _ data: Data) {
        conn.send(content: data, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }
}
