import Foundation

// MARK: - TS(HEVC + AAC) → fMP4 转封装（供 AVPlayer 播放 iOS 不支持的 HEVC-in-TS HLS）

struct HEVCSPSInfo {
    var profileSpace: Int = 0
    var tier: Int = 0
    var profileIdc: Int = 1
    var compat: [UInt8] = [0, 0, 0, 0]
    var constraint: [UInt8] = [0, 0, 0, 0, 0, 0]
    var levelIdc: Int = 0
    var chromaFormat: Int = 1
    var width: Int = 1920
    var height: Int = 1080
    var bitDepthLuma: Int = 0
    var bitDepthChroma: Int = 0
}

struct RemuxParams {
    var vps: Data
    var sps: Data
    var pps: [Data]
    var spsInfo: HEVCSPSInfo
    var srIdx: Int = 4
    var channels: Int = 2
}

struct RemuxAudioSample {
    let data: Data
    let dur: Int
}

struct RemuxResult {
    let params: RemuxParams?
    let segment: Data
}

private struct ByteWriter {
    var data = Data()
    mutating func u8(_ v: Int) { data.append(UInt8(v & 0xff)) }
    mutating func u16(_ v: Int) { data.append(UInt8((v >> 8) & 0xff)); data.append(UInt8(v & 0xff)) }
    mutating func u32(_ v: UInt32) {
        data.append(UInt8((v >> 24) & 0xff)); data.append(UInt8((v >> 16) & 0xff))
        data.append(UInt8((v >> 8) & 0xff)); data.append(UInt8(v & 0xff))
    }
    mutating func u64(_ v: UInt64) {
        for shift in stride(from: 56, through: 0, by: -8) { data.append(UInt8((v >> UInt64(shift)) & 0xff)) }
    }
    mutating func bytes(_ d: Data) { data.append(d) }
    mutating func bytes(_ a: [UInt8]) { data.append(contentsOf: a) }
    mutating func fourcc(_ s: String) { data.append(contentsOf: Array(s.utf8.prefix(4))) }
    mutating func zeros(_ n: Int) { data.append(contentsOf: [UInt8](repeating: 0, count: n)) }
}

private func makeBox(_ type: String, _ body: Data) -> Data {
    var w = ByteWriter()
    w.u32(UInt32(body.count + 8))
    w.fourcc(type)
    w.bytes(body)
    return w.data
}

private func makeBox(_ type: String, _ parts: [Data]) -> Data {
    var body = Data()
    for p in parts { body.append(p) }
    return makeBox(type, body)
}

private func makeFullBox(_ type: String, _ version: UInt8, _ flags: UInt32, _ body: Data) -> Data {
    var w = ByteWriter()
    w.u8(Int(version))
    w.u8(Int((flags >> 16) & 0xff))
    w.u8(Int((flags >> 8) & 0xff))
    w.u8(Int(flags & 0xff))
    w.bytes(body)
    return makeBox(type, w.data)
}

private func makeFullBox(_ type: String, _ version: UInt8, _ flags: UInt32, _ parts: [Data]) -> Data {
    var body = Data()
    for p in parts { body.append(p) }
    return makeFullBox(type, version, flags, body)
}

private let remuxSRTable: [Int] = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350]

enum TSRemuxer {

    // MARK: TS 解复用

    private struct RawPES {
        var pts: Int64?
        var dts: Int64?
        var chunks: [Data] = []
    }

    static func parsePMT(_ b: [UInt8]) -> (videoPid: Int?, audioPid: Int?) {
        let n = b.count
        var pmtPid: Int?
        var videoPid: Int?
        var audioPid: Int?
        var off = 0
        while off + 188 <= n {
            if b[off] != 0x47 { off += 1; continue }
            let pid = ((Int(b[off + 1]) & 0x1f) << 8) | Int(b[off + 2])
            let pusi = (b[off + 1] & 0x40) != 0
            let afc = Int((b[off + 3] >> 4) & 3)
            defer { off += 188 }
            if afc & 1 == 0 { continue }
            var p = off + 4
            if afc & 2 != 0 { p += 1 + Int(b[off + 4]) }
            if !pusi || p >= off + 188 { continue }
            let ptr = Int(b[p])
            p += 1 + ptr
            if pid == 0 && p + 8 <= off + 188 {
                let secLen = ((Int(b[p + 1]) & 0x0f) << 8) | Int(b[p + 2])
                var q = p + 8
                let end = p + 3 + secLen - 4
                while q + 4 <= end && q + 4 <= off + 188 {
                    let prog = (Int(b[q]) << 8) | Int(b[q + 1])
                    let mapPid = ((Int(b[q + 2]) & 0x1f) << 8) | Int(b[q + 3])
                    if prog != 0 { pmtPid = mapPid }
                    q += 4
                }
            } else if let target = pmtPid, pid == target && p + 12 <= off + 188 {
                let secLen = ((Int(b[p + 1]) & 0x0f) << 8) | Int(b[p + 2])
                let pil = ((Int(b[p + 10]) & 0x0f) << 8) | Int(b[p + 11])
                var q = p + 12 + pil
                let end = min(p + 3 + secLen - 4, off + 188)
                while q + 5 <= end {
                    let st = b[q]
                    let epid = ((Int(b[q + 1]) & 0x1f) << 8) | Int(b[q + 2])
                    let esl = ((Int(b[q + 3]) & 0x0f) << 8) | Int(b[q + 4])
                    if st == 0x24 && videoPid == nil { videoPid = epid }
                    else if st == 0x0f && audioPid == nil { audioPid = epid }
                    q += 5 + esl
                }
            }
        }
        return (videoPid, audioPid)
    }

    private static func readTimestamp(_ b: [UInt8], _ i: Int) -> Int64 {
        let b0 = Int64(b[i] & 0x0e) << 29
        let b1 = Int64(b[i + 1]) << 22
        let b2 = Int64(b[i + 2] & 0xfe) << 14
        let b3 = Int64(b[i + 3]) << 7
        let b4 = Int64(b[i + 4] & 0xfe) >> 1
        return b0 | b1 | b2 | b3 | b4
    }

    private static func extractPES(_ b: [UInt8], pid: Int) -> [RawPES] {
        var out: [RawPES] = []
        var cur: RawPES?
        let n = b.count
        var off = 0
        while off + 188 <= n {
            if b[off] != 0x47 { off += 1; continue }
            let pid2 = ((Int(b[off + 1]) & 0x1f) << 8) | Int(b[off + 2])
            if pid2 != pid { off += 188; continue }
            let pusi = (b[off + 1] & 0x40) != 0
            let afc = Int((b[off + 3] >> 4) & 3)
            if afc & 1 == 0 { off += 188; continue }
            var p = off + 4
            if afc & 2 != 0 { p += 1 + Int(b[off + 4]) }
            if p >= off + 188 { off += 188; continue }
            if pusi {
                if let c = cur { out.append(c) }
                cur = RawPES()
                let ptr = Int(b[p])
                p += 1 + ptr
                if !(p + 3 <= off + 188 && b[p] == 0 && b[p + 1] == 0 && b[p + 2] == 1) {
                    let lo = max(0, p - 2)
                    let hi = min(p + 4, off + 186)
                    if lo <= hi {
                        for k in lo...hi {
                            if b[k] == 0 && b[k + 1] == 0 && b[k + 2] == 1 { p = k; break }
                        }
                    }
                }
                if p + 9 <= off + 188 && b[p] == 0 && b[p + 1] == 0 && b[p + 2] == 1 {
                    let flags2 = b[p + 7]
                    let hlen = Int(b[p + 8])
                    var q = p + 9
                    let endHdr = p + 9 + hlen
                    if flags2 & 0x80 != 0 && q + 5 <= off + 188 {
                        cur?.pts = readTimestamp(b, q)
                        q += 5
                    }
                    if (flags2 & 0xc0) == 0xc0 && q + 5 <= off + 188 {
                        cur?.dts = readTimestamp(b, q)
                        q += 5
                    }
                    p = min(endHdr, off + 188)
                }
                if p < off + 188 {
                    cur?.chunks.append(Data(b[p..<off + 188]))
                }
            } else if cur != nil {
                cur?.chunks.append(Data(b[p..<off + 188]))
            }
            off += 188
        }
        if let c = cur { out.append(c) }
        return out.map { p in
            var d = Data()
            for c in p.chunks { d.append(c) }
            return RawPES(pts: p.pts, dts: p.dts, chunks: [d])
        }.map { p in
            var r = p
            r.chunks = p.chunks
            return r
        }
    }

    private static func splitNALs(_ data: Data) -> [Data] {
        let b = [UInt8](data)
        let n = b.count
        var out: [Data] = []
        var i = 0
        while i + 3 < n {
            if b[i] == 0 && b[i + 1] == 0 && b[i + 2] == 1 {
                let start = i + 3
                var j = start
                while j + 2 < n {
                    if b[j] == 0 && b[j + 1] == 0 {
                        if b[j + 2] == 1 { break }
                        if j + 3 < n && b[j + 2] == 0 && b[j + 3] == 1 { break }
                    }
                    j += 1
                }
                var end = j
                if end > start && b[end - 1] == 0 && j + 2 < n && b[j + 2] == 0 { end -= 1 }
                if end > start { out.append(Data(b[start..<end])) }
                i = j
            } else {
                i += 1
            }
        }
        return out
    }

    // MARK: SPS 解析

    private final class BitReader {
        let buf: [UInt8]
        var pos = 0
        init(_ buf: [UInt8]) { self.buf = buf }
        func bit() -> Int {
            let byte = (pos >> 3) < buf.count ? buf[pos >> 3] : 0
            let v = (Int(byte) >> (7 - (pos & 7))) & 1
            pos += 1
            return v
        }
        func bits(_ n: Int) -> Int {
            var v = 0
            for _ in 0..<n { v = v * 2 + bit() }
            return v
        }
        func ue() -> Int {
            var z = 0
            while bit() == 0 && z < 32 { z += 1 }
            var v = 0
            for _ in 0..<z { v = v * 2 + bit() }
            let base = (1 << z) - 1
            return base + v
        }
    }

    private static func rbsp(_ nal: Data) -> [UInt8] {
        let bytes = [UInt8](nal)
        var out: [UInt8] = []
        var i = 0
        while i < bytes.count {
            if i >= 2 && bytes[i] == 3 && bytes[i - 1] == 0 && bytes[i - 2] == 0 {
                i += 1
                continue
            }
            out.append(bytes[i])
            i += 1
        }
        return out
    }

    static func parseSPS(_ nal: Data) -> HEVCSPSInfo? {
        var info = HEVCSPSInfo()
        guard nal.count > 4 else { return nil }
        let rb = rbsp(nal.subdata(in: 2..<nal.count))
        let br = BitReader(rb)
        _ = br.bits(4)          // sps_video_parameter_set_id
        let maxSub = br.bits(3) // sps_max_sub_layers_minus1
        _ = br.bit()            // temporal_id_nesting_flag
        info.profileSpace = br.bits(2)
        info.tier = br.bit()
        info.profileIdc = br.bits(5)
        info.compat = (0..<4).map { _ in UInt8(br.bits(8)) }
        info.constraint = (0..<6).map { _ in UInt8(br.bits(8)) }
        info.levelIdc = br.bits(8)
        var subProfile: [Int] = []
        var subLevel: [Int] = []
        for _ in 0..<maxSub {
            subProfile.append(br.bit())
            subLevel.append(br.bit())
        }
        if maxSub > 0 {
            for _ in maxSub..<8 { _ = br.bits(2) }
        }
        if maxSub > 0 {
            for i in 0..<maxSub {
                if subProfile[i] == 1 {
                    _ = br.bits(2); _ = br.bit(); _ = br.bits(5); _ = br.bits(32); _ = br.bits(48)
                }
                if subLevel[i] == 1 { _ = br.bits(8) }
            }
        }
        _ = br.ue() // sps_seq_parameter_set_id
        info.chromaFormat = br.ue()
        if info.chromaFormat == 3 { _ = br.bit() }
        let w = br.ue()
        let h = br.ue()
        if w > 0 && h > 0 {
            info.width = w
            info.height = h
        }
        let confFlag = br.bit()
        if confFlag == 1 {
            _ = br.ue(); _ = br.ue(); _ = br.ue(); _ = br.ue()
        }
        info.bitDepthLuma = br.ue()
        info.bitDepthChroma = br.ue()
        return info
    }

    // MARK: fMP4 init segment

    private static func descriptorLength(_ n: Int) -> Data {
        if n < 128 { return Data([UInt8(n)]) }
        return Data([UInt8(0x80 | ((n >> 21) & 0x7f)), UInt8(0x80 | ((n >> 14) & 0x7f)),
                     UInt8(0x80 | ((n >> 7) & 0x7f)), UInt8(n & 0x7f)])
    }

    private static func buildEsds(srIdx: Int, channels: Int) -> Data {
        let objType = 2
        let asc0 = (objType << 3) | (srIdx >> 1)
        let asc1 = ((srIdx & 1) << 7) | (channels << 3)
        var dsi = ByteWriter()
        dsi.u8(0x05); dsi.bytes(descriptorLength(2)); dsi.u8(asc0); dsi.u8(asc1)
        var dcBody = ByteWriter()
        dcBody.u8(0x40); dcBody.u8(0x15)
        dcBody.u8(0); dcBody.u8(0); dcBody.u8(0)
        dcBody.u32(0); dcBody.u32(0)
        dcBody.bytes(dsi.data)
        var dc = ByteWriter()
        dc.u8(0x04); dc.bytes(descriptorLength(dcBody.data.count)); dc.bytes(dcBody.data)
        let sl = Data([0x06, 0x01, 0x02])
        var esBody = ByteWriter()
        esBody.u16(0); esBody.u8(0); esBody.bytes(dc.data); esBody.bytes(sl)
        var es = ByteWriter()
        es.u8(0x03); es.bytes(descriptorLength(esBody.data.count)); es.bytes(esBody.data)
        return makeFullBox("esds", 0, 0, es.data)
    }

    static func buildInit(_ p: RemuxParams) -> Data {
        let sps = p.spsInfo
        let width = max(sps.width, 16)
        let height = max(sps.height, 16)
        let sr = (p.srIdx >= 0 && p.srIdx < remuxSRTable.count) ? remuxSRTable[p.srIdx] : 44100
        let matrix = matrixData()

        // ftyp
        var ftypW = ByteWriter()
        ftypW.fourcc("iso5"); ftypW.u32(512); ftypW.fourcc("iso6"); ftypW.fourcc("mp41"); ftypW.fourcc("iso5")
        let ftyp = makeBox("ftyp", ftypW.data)

        // mvhd
        var mvhdBody = ByteWriter()
        mvhdBody.u32(0); mvhdBody.u32(0)             // creation/modification
        mvhdBody.u32(1000); mvhdBody.u32(0)          // timescale, duration
        mvhdBody.u32(0x00010000); mvhdBody.u16(0x0100); mvhdBody.u16(0); mvhdBody.u32(0); mvhdBody.u32(0)
        mvhdBody.bytes(matrix)
        mvhdBody.zeros(24)
        mvhdBody.u32(3)
        let mvhd = makeFullBox("mvhd", 0, 0, mvhdBody.data)

        // video trak
        let tkhdV = buildTkhd(trackId: 1, volume: 0, width: width, height: height, matrix: matrix)
        let mdhdV = buildMdhd(timescale: 90000)
        let hdlrV = buildHdlr(type: "vide", name: "VideoHandler")
        let vmhd = makeFullBox("vmhd", 0, 1, { var w = ByteWriter(); w.u16(0); w.u16(0); w.u16(0); w.u16(0); return w.data }())
        let dinf = makeBox("dinf", [makeFullBox("dref", 0, 0, { var w = ByteWriter(); w.u32(1); w.bytes(makeFullBox("url ", 0, 1, Data())); return w.data }())])

        // hvcC
        var hvcHead = ByteWriter()
        hvcHead.u8(1)
        hvcHead.u8((sps.profileSpace << 6) | (sps.tier << 5) | (sps.profileIdc & 0x1f))
        hvcHead.bytes(sps.compat)
        hvcHead.bytes(sps.constraint)
        hvcHead.u8(sps.levelIdc)
        hvcHead.u16(0xF000)
        hvcHead.u8(0xFC)
        hvcHead.u8(0xFC | (sps.chromaFormat & 3))
        hvcHead.u8(0xF8 | (sps.bitDepthLuma & 7))
        hvcHead.u8(0xF8 | (sps.bitDepthChroma & 7))
        hvcHead.u16(0)
        hvcHead.u8(0x0F)
        hvcHead.u8(0)
        hvcHead.u8(3)
        var arraysData = Data()
        func addArray(_ type: Int, _ nalus: [Data]) {
            var w = ByteWriter()
            w.u8(0x80 | type)
            w.u16(nalus.count)
            for n in nalus { w.u16(n.count); w.bytes(n) }
            arraysData.append(w.data)
        }
        addArray(32, [p.vps])
        addArray(33, [p.sps])
        addArray(34, p.pps)
        let hvcC = makeBox("hvcC", hvcHead.data + arraysData)

        var visW = ByteWriter()
        visW.zeros(6); visW.u16(1)
        visW.u16(0); visW.u16(0); visW.u32(0); visW.u32(0); visW.u32(0)
        visW.u16(width); visW.u16(height)
        visW.u32(0x00480000); visW.u32(0x00480000)
        visW.u32(0); visW.u16(1)
        visW.zeros(32); visW.u16(0x0018); visW.u16(0xFFFF)
        let hvc1 = makeBox("hvc1", [visW.data, hvcC])
        let stsdV = makeFullBox("stsd", 0, 0, { var w = ByteWriter(); w.u32(1); w.bytes(hvc1); return w.data }())
        let stblV = makeBox("stbl", [
            stsdV,
            makeFullBox("stts", 0, 0, { var w = ByteWriter(); w.u32(0); return w.data }()),
            makeFullBox("stsc", 0, 0, { var w = ByteWriter(); w.u32(0); return w.data }()),
            makeFullBox("stsz", 0, 0, { var w = ByteWriter(); w.u32(0); w.u32(0); return w.data }()),
            makeFullBox("stco", 0, 0, { var w = ByteWriter(); w.u32(0); return w.data }())
        ])
        let minfV = makeBox("minf", [vmhd, dinf, stblV])
        let mdiaV = makeBox("mdia", [mdhdV, hdlrV, minfV])
        let trakV = makeBox("trak", [tkhdV, mdiaV])

        // audio trak
        let tkhdA = buildTkhd(trackId: 2, volume: 0x0100, width: 0, height: 0, matrix: matrix)
        let mdhdA = buildMdhd(timescale: sr)
        let hdlrA = buildHdlr(type: "soun", name: "SoundHandler")
        let smhd = makeFullBox("smhd", 0, 0, { var w = ByteWriter(); w.u16(0); w.u16(0); return w.data }())
        let esds = buildEsds(srIdx: p.srIdx, channels: p.channels)
        var audW = ByteWriter()
        audW.zeros(6); audW.u16(1)
        audW.u16(0); audW.u16(0); audW.u32(0)
        audW.u16(p.channels); audW.u16(16); audW.u16(0); audW.u16(0)
        audW.u32(UInt32(sr << 16))
        let mp4a = makeBox("mp4a", [audW.data, esds])
        let stsdA = makeFullBox("stsd", 0, 0, { var w = ByteWriter(); w.u32(1); w.bytes(mp4a); return w.data }())
        let stblA = makeBox("stbl", [
            stsdA,
            makeFullBox("stts", 0, 0, { var w = ByteWriter(); w.u32(0); return w.data }()),
            makeFullBox("stsc", 0, 0, { var w = ByteWriter(); w.u32(0); return w.data }()),
            makeFullBox("stsz", 0, 0, { var w = ByteWriter(); w.u32(0); w.u32(0); return w.data }()),
            makeFullBox("stco", 0, 0, { var w = ByteWriter(); w.u32(0); return w.data }())
        ])
        let minfA = makeBox("minf", [smhd, dinf, stblA])
        let mdiaA = makeBox("mdia", [mdhdA, hdlrA, minfA])
        let trakA = makeBox("trak", [tkhdA, mdiaA])

        // mvex
        let trexV = makeFullBox("trex", 0, 0, { var w = ByteWriter(); w.u32(1); w.u32(1); w.u32(0); w.u32(0); w.u32(0x01010000); return w.data }())
        let trexA = makeFullBox("trex", 0, 0, { var w = ByteWriter(); w.u32(2); w.u32(1); w.u32(0); w.u32(0); w.u32(0x02000000); return w.data }())
        let mvex = makeBox("mvex", [trexV, trexA])

        let moov = makeBox("moov", [mvhd, trakV, trakA, mvex])
        return ftyp + moov
    }

    private static func matrixData() -> Data {
        var w = ByteWriter()
        w.u32(0x00010000); w.u32(0); w.u32(0)
        w.u32(0); w.u32(0x00010000); w.u32(0)
        w.u32(0); w.u32(0); w.u32(0x40000000)
        return w.data
    }

    private static func buildTkhd(trackId: Int, volume: Int, width: Int, height: Int, matrix: Data) -> Data {
        var w = ByteWriter()
        w.u32(0); w.u32(0)
        w.u32(UInt32(trackId)); w.u32(0); w.u32(0)
        w.u32(0); w.u32(0)
        w.u16(volume); w.u16(0); w.u16(0); w.u16(0)
        w.bytes(matrix)
        w.u32(UInt32(width << 16)); w.u32(UInt32(height << 16))
        return makeFullBox("tkhd", 0, 3, w.data)
    }

    private static func buildMdhd(timescale: Int) -> Data {
        var w = ByteWriter()
        w.u32(0); w.u32(0)
        w.u32(UInt32(timescale)); w.u32(0)
        w.u16(0x55c4); w.u16(0)
        return makeFullBox("mdhd", 0, 0, w.data)
    }

    private static func buildHdlr(type: String, name: String) -> Data {
        var w = ByteWriter()
        w.u32(0)
        w.fourcc(type)
        w.u32(0); w.u32(0); w.u32(0)
        w.bytes(Data(name.utf8))
        w.u8(0)
        return makeFullBox("hdlr", 0, 0, w.data)
    }

    // MARK: 媒体分片

    private struct VideoSample {
        let data: Data
        let dts: Int64
        let pts: Int64
        let dur: Int
        let cto: Int32
        let sync: Bool
    }

    static func remux(ts: Data, segDur: Double, seq: Int) throws -> RemuxResult {
        let b = [UInt8](ts)
        let (videoPid, audioPid) = parsePMT(b)
        guard let videoPid else { throw AnimeError.message("TS 流中没有视频轨") }

        let vpes = extractPES(b, pid: videoPid)
        var vSamples: [VideoSample] = []
        var params: RemuxParams?
        for p in vpes {
            guard let raw = p.chunks.first, !raw.isEmpty else { continue }
            let nals = splitNALs(raw)
            guard !nals.isEmpty else { continue }
            var sampleW = ByteWriter()
            var isSync = false
            var vps: Data?
            var sps: Data?
            var pps: [Data] = []
            for nal in nals {
                guard let first = nal.first else { continue }
                let t = (Int(first) >> 1) & 0x3f
                if t == 19 || t == 20 || t == 21 { isSync = true }
                if t == 32 { vps = nal }
                if t == 33 { sps = nal }
                if t == 34 { pps.append(nal) }
                sampleW.u32(UInt32(nal.count))
                sampleW.bytes(nal)
            }
            let pts = p.pts ?? p.dts ?? 0
            let dts = p.dts ?? p.pts ?? 0
            if params == nil, let vps, let sps, !pps.isEmpty, let spsInfo = parseSPS(sps) {
                params = RemuxParams(vps: vps, sps: sps, pps: pps, spsInfo: spsInfo)
            }
            vSamples.append(VideoSample(data: sampleW.data, dts: dts, pts: pts, dur: 0, cto: 0, sync: isSync))
        }
        guard !vSamples.isEmpty else { throw AnimeError.message("没有解析到视频帧") }

        // audio
        var aSamples: [RemuxAudioSample] = []
        var srIdx = params?.srIdx ?? 4
        var channels = params?.channels ?? 2
        var firstAudioPts: Int64?
        if let audioPid {
            let apes = extractPES(b, pid: audioPid)
            firstAudioPts = apes.compactMap { $0.pts }.first
            var all = Data()
            for p in apes { if let c = p.chunks.first { all.append(c) } }
            let ab = [UInt8](all)
            var j = 0
            var foundAudio = false
            while j + 7 < ab.count {
                if ab[j] == 0xff && (ab[j + 1] & 0xf0) == 0xf0 {
                    let sIdx = Int((ab[j + 2] >> 2) & 0xf)
                    let ch = ((Int(ab[j + 2]) & 1) << 2) | ((Int(ab[j + 3]) >> 6) & 3)
                    let flen = ((Int(ab[j + 3]) & 3) << 11) | (Int(ab[j + 4]) << 3) | ((Int(ab[j + 5]) >> 5) & 7)
                    let hdrLen = (ab[j + 1] & 1) != 0 ? 7 : 9
                    if flen < hdrLen || j + flen > ab.count { break }
                    if !foundAudio {
                        srIdx = sIdx
                        channels = ch == 0 ? 2 : ch
                        foundAudio = true
                    }
                    aSamples.append(RemuxAudioSample(data: Data(ab[(j + hdrLen)..<(j + flen)]), dur: 1024))
                    j += flen
                } else {
                    j += 1
                }
            }
        }
        if var pr = params {
            if !aSamples.isEmpty {
                pr.srIdx = srIdx
                pr.channels = channels
            }
            params = pr
        }
        guard !aSamples.isEmpty else { throw AnimeError.message("没有解析到音频帧") }

        // durations
        let firstDts = vSamples[0].dts
        let segTicks = Int64((segDur * 90000.0).rounded())
        var prepared: [VideoSample] = []
        for i in 0..<vSamples.count {
            let cur = vSamples[i]
            let nextDts = i + 1 < vSamples.count ? vSamples[i + 1].dts : firstDts + segTicks
            var d = Int(nextDts - cur.dts)
            if d <= 0 { d = 3000 }
            let cto = Int32(clamping: cur.pts - cur.dts)
            prepared.append(VideoSample(data: cur.data, dts: cur.dts, pts: cur.pts, dur: d, cto: cto, sync: cur.sync && i == 0 ? true : cur.sync))
        }
        let firstVideoPts = prepared[0].pts
        let sr = (srIdx >= 0 && srIdx < remuxSRTable.count) ? remuxSRTable[srIdx] : 44100
        let audioBase = firstAudioPts ?? firstVideoPts
        let audioTfdt = Int64((Double(audioBase) * Double(sr) / 90000.0).rounded(.down))

        let segment = buildSegment(video: prepared, audio: aSamples, videoTfdt: firstDts, audioTfdt: audioTfdt, seq: seq)
        return RemuxResult(params: params, segment: segment)
    }

    private static func buildSegment(video: [VideoSample], audio: [RemuxAudioSample], videoTfdt: Int64, audioTfdt: Int64, seq: Int) -> Data {
        // styp
        var stypW = ByteWriter()
        stypW.fourcc("msdh"); stypW.u32(0); stypW.fourcc("msdh"); stypW.fourcc("msix")
        let styp = makeBox("styp", stypW.data)

        // video trun
        var vTrunBody = ByteWriter()
        vTrunBody.u32(UInt32(video.count))
        vTrunBody.u32(0) // data_offset placeholder
        for s in video {
            vTrunBody.u32(UInt32(s.dur))
            vTrunBody.u32(UInt32(s.data.count))
            vTrunBody.u32(s.sync ? 0x02000000 : 0x01010000)
            vTrunBody.u32(UInt32(bitPattern: s.cto))
        }
        let vTrun = makeFullBox("trun", 1, 0xF01, vTrunBody.data)
        var vTfhdBody = ByteWriter(); vTfhdBody.u32(1)
        let vTfhd = makeFullBox("tfhd", 0, 0x020000, vTfhdBody.data)
        var vTfdtBody = ByteWriter(); vTfdtBody.u64(UInt64(videoTfdt))
        let vTfdt = makeFullBox("tfdt", 1, 0, vTfdtBody.data)
        let vTraf = makeBox("traf", [vTfhd, vTfdt, vTrun])

        // audio trun
        var aTrunBody = ByteWriter()
        aTrunBody.u32(UInt32(audio.count))
        aTrunBody.u32(0)
        for s in audio {
            aTrunBody.u32(UInt32(s.dur))
            aTrunBody.u32(UInt32(s.data.count))
        }
        let aTrun = makeFullBox("trun", 0, 0x301, aTrunBody.data)
        var aTfhdBody = ByteWriter(); aTfhdBody.u32(2)
        let aTfhd = makeFullBox("tfhd", 0, 0x020000, aTfhdBody.data)
        var aTfdtBody = ByteWriter(); aTfdtBody.u64(UInt64(audioTfdt))
        let aTfdt = makeFullBox("tfdt", 1, 0, aTfdtBody.data)
        let aTraf = makeBox("traf", [aTfhd, aTfdt, aTrun])

        var mfhdBody = ByteWriter(); mfhdBody.u32(UInt32(seq))
        let mfhd = makeFullBox("mfhd", 0, 0, mfhdBody.data)
        let moof = makeBox("moof", [mfhd, vTraf, aTraf])

        var videoData = Data(); for s in video { videoData.append(s.data) }
        var audioData = Data(); for s in audio { audioData.append(s.data) }
        let mdat = makeBox("mdat", videoData + audioData)

        // patch data offsets
        var moofBytes = [UInt8](moof)
        let mfhdSize = 16
        let vTrafStart = 8 + mfhdSize
        let tfhdSize = 16
        let tfdtSize = 20
        let vTrunStart = vTrafStart + 8 + tfhdSize + tfdtSize
        let vDataOffsetPos = vTrunStart + 8 + 8
        let vDataOffset = UInt32(moofBytes.count + 8)
        writeU32(&moofBytes, at: vDataOffsetPos, value: vDataOffset)

        let aTrafStart = vTrafStart + vTraf.count
        let aTrunStart = aTrafStart + 8 + tfhdSize + tfdtSize
        let aDataOffsetPos = aTrunStart + 8 + 8
        let aDataOffset = vDataOffset + UInt32(videoData.count)
        writeU32(&moofBytes, at: aDataOffsetPos, value: aDataOffset)

        return styp + Data(moofBytes) + mdat
    }

    private static func writeU32(_ arr: inout [UInt8], at index: Int, value: UInt32) {
        guard index >= 0, index + 4 <= arr.count else { return }
        arr[index] = UInt8((value >> 24) & 0xff)
        arr[index + 1] = UInt8((value >> 16) & 0xff)
        arr[index + 2] = UInt8((value >> 8) & 0xff)
        arr[index + 3] = UInt8(value & 0xff)
    }

    // MARK: 播放列表解析

    static func parsePlaylist(_ text: String, base: URL) -> [(url: URL, dur: Double)] {
        var out: [(URL, Double)] = []
        var pendingDur: Double = 0
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("#EXTINF:") {
                let rest = String(line.dropFirst("#EXTINF:".count))
                let num = rest.components(separatedBy: ",").first ?? ""
                pendingDur = Double(num.trimmingCharacters(in: .whitespaces)) ?? 0
            } else if line.hasPrefix("#") {
                continue
            } else if let url = URL(string: line, relativeTo: base)?.absoluteURL {
                if pendingDur <= 0 { pendingDur = 5 }
                out.append((url, pendingDur))
                pendingDur = 0
            }
        }
        return out
    }

    static func firstVariantURL(_ text: String, base: URL) -> URL? {
        bestVariantURL(text, base: base)
    }

    /// 从 master playlist 中选择带视频轨、码率最高的 variant（避免选中音频轨导致「有声音没画面」）。
    static func bestVariantURL(_ text: String, base: URL) -> URL? {
        var pendingAttrs: String?
        var best: (url: URL, hasVideo: Bool, bandwidth: Int)?
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("#EXT-X-STREAM-INF:") {
                pendingAttrs = line
                continue
            }
            guard let attrs = pendingAttrs, !line.hasPrefix("#") else { continue }
            pendingAttrs = nil
            guard let url = URL(string: line, relativeTo: base)?.absoluteURL else { continue }
            let upper = attrs.uppercased()
            let hasVideoCodec = upper.contains("AVC1") || upper.contains("AVC3") || upper.contains("HVC1")
                || upper.contains("HEV1") || upper.contains("VP09") || upper.contains("AV01")
            let hasResolution = upper.contains("RESOLUTION=")
            // 有些源不写 CODECS，但有 RESOLUTION 通常也是视频轨；纯音频轨一般两者都没有。
            let hasVideo = hasVideoCodec || hasResolution
            let bandwidth = Self.attributeInt("BANDWIDTH", in: upper)
            if let current = best {
                if hasVideo != current.hasVideo {
                    if hasVideo { best = (url, hasVideo, bandwidth) }
                } else if bandwidth > current.bandwidth {
                    best = (url, hasVideo, bandwidth)
                }
            } else {
                best = (url, hasVideo, bandwidth)
            }
        }
        return best?.url
    }

    private static func attributeInt(_ name: String, in upperLine: String) -> Int {
        guard let range = upperLine.range(of: name + "=") else { return 0 }
        let rest = upperLine[range.upperBound...]
        let digits = rest.prefix { $0.isNumber }
        return Int(digits) ?? 0
    }
}
