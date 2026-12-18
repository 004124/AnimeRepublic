import Foundation
import Compression

struct MusicLyricLine: Identifiable, Hashable {
    let id = UUID()
    let time: Double
    let text: String
}

/// 第五个内置源：酷我音乐（由 韩小圈.js 原生移植）
enum BuiltinHanxiaoquan {
    private static let apiBase = "http://wapi.kuwo.cn"
    private static let searchBase = "https://search.kuwo.cn"
    private static let pageSize = 30

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    private static let categories: [(id: String, name: String)] = [
        ("1", "华语男"), ("2", "华语女"), ("3", "华语组合"),
        ("4", "日韩男"), ("5", "日韩女"), ("6", "日韩组合"),
        ("7", "欧美男"), ("8", "欧美女"), ("9", "欧美组合"),
        ("0", "其他")
    ]

    private static func str(_ any: Any?) -> String {
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }

    private static func int(_ any: Any?) -> Int {
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) ?? 0 }
        return 0
    }

    private static func formatPic(_ pic: String) -> String {
        if pic.isEmpty { return "" }
        if pic.hasPrefix("//") { return "https:" + pic }
        return pic
    }

    private static func cleanText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        text = text.replacingOccurrences(of: "&#39;", with: "'")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fetch(_ urlString: String, referer: String, ua: String) async throws -> [String: Any] {
        guard let url = URL(string: AnimeURL.encode(urlString)) else {
            throw AnimeError.message("酷我接口地址无效")
        }
        var lastError: Error = AnimeError.message("酷我请求失败")
        for attempt in 0..<2 {
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            request.setValue(ua, forHTTPHeaderField: "User-Agent")
            request.setValue(referer, forHTTPHeaderField: "Referer")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            do {
                let (data, response) = try await session.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                    throw AnimeError.message("酷我返回 HTTP \(http.statusCode)")
                }
                guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw AnimeError.message("酷我返回数据格式异常")
                }
                return obj
            } catch let e as AnimeError {
                lastError = e
            } catch {
                lastError = AnimeError.message("酷我请求失败：\(error.localizedDescription)")
            }
            if attempt == 0 {
                try? await Task.sleep(nanoseconds: 350_000_000)
            }
        }
        throw lastError
    }

    private static func fetchAPI(_ path: String) async throws -> [String: Any] {
        var lastError: Error = AnimeError.message("酷我接口请求失败")
        for base in ["https://wapi.kuwo.cn", "http://wapi.kuwo.cn"] {
            do {
                return try await fetch(base + path,
                                       referer: "http://www.kuwo.cn/",
                                       ua: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36")
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private static func mapArtist(_ row: [String: Any]) -> AnimeItem? {
        let id = str(row["id"])
        guard !id.isEmpty else { return nil }
        let pic = str(row["pic300"]).isEmpty ? (str(row["pic"]).isEmpty ? str(row["pic120"]) : str(row["pic"])) : str(row["pic300"])
        return AnimeItem(id: id,
                         name: str(row["name"]),
                         pic: formatPic(pic),
                         remark: "",
                         year: "",
                         area: "",
                         cid: "")
    }

    static func categoriesList() -> [AnimeChannel] {
        categories.map { AnimeChannel(id: $0.id, name: $0.name, types: [], areas: [], years: []) }
    }

    static func videos(channel: String, page: Int) async throws -> (items: [AnimeItem], total: Int) {
        let cid = channel.isEmpty ? "1" : channel
        let pg = max(1, page)
        let root = try await fetchAPI("/api/www/artist/artistInfo?category=\(cid)&prefix=&pn=\(pg)&rn=\(pageSize)")
        let data = root["data"] as? [String: Any] ?? [:]
        let rows = data["artistList"] as? [[String: Any]] ?? []
        let items = rows.compactMap(mapArtist)
        let explicit = int(data["total"])
        let total = max(explicit, items.count)
        return (items, total)
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        let keyword = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return [] }
        let pg = max(1, page)
        let pageNum = (pg - 1) * pageSize
        let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? keyword
        let url = "\(searchBase)/r.s?client=kt&pn=\(pageNum)&rn=\(pageSize)&all=\(encoded)&vipver=1&ft=artist&encoding=utf8&rformat=json&mobi=1"
        let root = try await fetch(url,
                                   referer: "http://www.kuwo.cn/",
                                   ua: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
        let rows = root["abslist"] as? [[String: Any]] ?? []
        let basePic = str(root["BASEPICPATH"]).isEmpty ? "http://img1.kuwo.cn/star/starheads/" : str(root["BASEPICPATH"])
        return rows.compactMap { row in
            let aid = str(row["ARTISTID"]).isEmpty ? str(row["DC_TARGETID"]) : str(row["ARTISTID"])
            guard !aid.isEmpty else { return nil }
            var pic = str(row["hts_PICPATH"])
            if pic.isEmpty && !str(row["PICPATH"]).isEmpty {
                pic = basePic + str(row["PICPATH"])
            }
            let songs = int(row["SONGNUM"])
            return AnimeItem(id: aid,
                             name: str(row["ARTIST"]).isEmpty ? str(row["NAME"]) : str(row["ARTIST"]),
                             pic: formatPic(pic),
                             remark: "歌曲 : \(songs)首",
                             year: "",
                             area: "",
                             cid: "")
        }
    }

    static func detail(id: String) async throws -> AnimeDetail {
        let artistId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !artistId.isEmpty else { throw AnimeError.message("歌手ID为空") }
        let infoRoot = try? await fetchAPI("/api/www/artist/artist?artistid=\(artistId)")
        let info = infoRoot?["data"] as? [String: Any] ?? [:]

        // 先取第 1 页拿到总数，再并发拉取其余页，避免 10 页串行导致偶发超时/空白
        let firstRoot = try await fetchAPI("/api/www/artist/artistMusic?artistid=\(artistId)&pn=1&rn=\(pageSize)")
        let firstData = firstRoot["data"] as? [String: Any] ?? [:]
        var pageLists: [[[String: Any]]] = []
        pageLists.append(firstData["list"] as? [[String: Any]] ?? [])
        let total = int(firstData["total"])
        let pageCount: Int
        if total > 0 {
            pageCount = min(10, max(1, (total + pageSize - 1) / pageSize))
        } else {
            pageCount = (pageLists[0].count >= pageSize) ? 10 : 1
        }
        if pageCount > 1 {
            var fetched = [[[String: Any]]](repeating: [], count: pageCount)
            fetched[0] = pageLists[0]
            await withTaskGroup(of: (Int, [[String: Any]]).self) { group in
                for p in 2...pageCount {
                    group.addTask {
                        let root = try? await fetchAPI("/api/www/artist/artistMusic?artistid=\(artistId)&pn=\(p)&rn=\(pageSize)")
                        let data = root?["data"] as? [String: Any] ?? [:]
                        let list = (int(root?["code"]) == 200) ? (data["list"] as? [[String: Any]] ?? []) : []
                        return (p, list)
                    }
                }
                for await (p, list) in group {
                    if p >= 1 && p <= pageCount { fetched[p - 1] = list }
                }
            }
            pageLists = fetched
        }

        var songs: [(name: String, rid: String, album: String)] = []
        var fallbackArtist = ""
        for list in pageLists {
            for row in list {
                let name = str(row["name"]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { continue }
                if fallbackArtist.isEmpty { fallbackArtist = str(row["artist"]) }
                songs.append((name, str(row["rid"]), str(row["album"])))
                if songs.count >= 300 { break }
            }
            if songs.count >= 300 { break }
        }

        var displayName = str(info["name"]).replacingOccurrences(of: "&nbsp;", with: " ")
        if displayName.isEmpty { displayName = fallbackArtist.isEmpty ? artistId : fallbackArtist }

        var titles: [String] = []
        var urls: [String] = []
        for song in songs {
            let name = song.name.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let display = song.album.isEmpty ? name : "\(name) - \(song.album)"
            titles.append(display)
            urls.append("kuwo:\(song.rid)")
        }
        let pic = str(info["pic300"]).isEmpty ? (str(info["pic"]).isEmpty ? str(info["pic120"]) : str(info["pic"])) : str(info["pic300"])
        let content = cleanText(str(info["info"]))
        let parts: [AnimePart] = titles.isEmpty ? [] : [
            AnimePart(play: "kuwo", playZh: "酷我音乐", episodes: titles, directURLs: urls)
        ]
        return AnimeDetail(id: artistId,
                           name: displayName,
                           pic: formatPic(pic),
                           year: "",
                           area: "",
                           remark: "歌曲 : \(songs.count)首",
                           actor: displayName,
                           director: "",
                           content: content.isEmpty ? "暂无歌手简介" : content,
                           parts: parts)
    }

    /// 解析歌曲播放地址：优先无损 FLAC，其次 320K、128K MP3
    static func playURL(songId: String) async throws -> String {
        let rid = songId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rid.isEmpty else { throw AnimeError.message("歌曲ID为空") }
        let qualities: [(Int, String)] = [(2000, "flac"), (320, "mp3"), (128, "mp3")]
        for (bitrate, format) in qualities {
            let url = "https://nmobi.kuwo.cn/mobi.s?f=web&user=0&source=kwplayer_ar_4.4.2.7_B_nuoweida_vh.apk&type=convert_url_with_sign&rid=\(rid)&bitrate=\(bitrate)&format=\(format)"
            let root = try? await fetch(url,
                                        referer: "https://www.kuwo.cn/",
                                        ua: "Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36")
            if let root, int(root["code"]) == 200,
               let data = root["data"] as? [String: Any] {
                let play = str(data["url"])
                if !play.isEmpty { return play }
            }
        }
        throw AnimeError.message("未获取到播放地址")
    }

    private static let lyricLock = NSLock()
    private static var lyricCache: [String: [MusicLyricLine]] = [:]

    /// 酷我歌词：先走 songinfoandlrc；部分歌曲会返回 301「音乐查询失败」，
    /// 此时回退到 mlyric.kuwo.cn（zlib + base64 + 7 字节 XOR 解密 LRC）。
    static func lyrics(songId: String) async -> [MusicLyricLine] {
        let rid = songId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rid.isEmpty else { return [] }
        lyricLock.lock()
        if let cached = lyricCache[rid] {
            lyricLock.unlock()
            return cached
        }
        lyricLock.unlock()

        var result: [MusicLyricLine] = []
        let url = "https://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId=\(rid)&httpsStatus=1"
        if let root = try? await fetch(url,
                                       referer: "https://www.kuwo.cn/",
                                       ua: "Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Mobile/15E148 Safari/604.1"),
           let data = root["data"] as? [String: Any],
           let rows = data["lrclist"] as? [[String: Any]] {
            for row in rows {
                let text = str(row["lineLyric"]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                let time = Double(str(row["time"])) ?? 0
                result.append(MusicLyricLine(time: time, text: text))
            }
        }
        if result.isEmpty {
            result = await lyricsFallback(rid: rid)
        }
        result.sort { $0.time < $1.time }
        if !result.isEmpty {
            lyricLock.lock()
            lyricCache[rid] = result
            lyricLock.unlock()
        }
        return result
    }

    private static func lyricsFallback(rid: String) async -> [MusicLyricLine] {
        let urlString = "http://mlyric.kuwo.cn/mobi.s?f=web&type=lyric&lrcx=1&rid=\(rid)&encode=utf8"
        guard let url = URL(string: urlString) else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148", forHTTPHeaderField: "User-Agent")
        guard let (raw, _) = try? await session.data(for: request) else { return [] }
        let bytes = [UInt8](raw)
        guard bytes.count > 16 else { return [] }
        // 响应头 TP=content\r\nlrcx=1\r\n\r\n 之后是 zlib 压缩数据
        var bodyStart = 0
        let marker: [UInt8] = [13, 10, 13, 10]
        if bytes.count >= 4 {
            for i in 0..<(bytes.count - 3) {
                if bytes[i] == marker[0] && bytes[i+1] == marker[1] && bytes[i+2] == marker[2] && bytes[i+3] == marker[3] {
                    bodyStart = i + 4
                    break
                }
            }
        }
        guard bodyStart > 0 else { return [] }
        let compressed = Data(bytes[bodyStart...])
        guard let inflated = inflateZlib(compressed),
              let b64 = String(data: inflated, encoding: .utf8),
              let decoded = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) else { return [] }
        let key = Array("yeelion".utf8)
        var outBytes = [UInt8](decoded)
        if !key.isEmpty {
            for i in 0..<outBytes.count {
                outBytes[i] ^= key[i % key.count]
            }
        }
        let lrc = String(decoding: outBytes, as: UTF8.self)
        var lines: [MusicLyricLine] = []
        for rawLine in lrc.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { continue }
            let tag = String(line[line.index(after: line.startIndex)..<close])
            let comps = tag.split(separator: ":")
            guard comps.count == 2, let minutes = Int(comps[0]), let seconds = Double(comps[1]) else { continue }
            var text = String(line[line.index(after: close)...])
            while let l = text.firstIndex(of: "<"), let r = text[l...].firstIndex(of: ">") {
                text.removeSubrange(l...r)
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            lines.append(MusicLyricLine(time: Double(minutes) * 60 + seconds, text: text))
        }
        return lines
    }

    private static func inflateZlib(_ data: Data) -> Data? {
        // Compression 框架的 COMPRESSION_ZLIB 是 raw DEFLATE；酷我返回的是 zlib 封装，
        // 需要去掉 2 字节 zlib 头和末尾 4 字节 adler32 校验
        guard data.count > 6 else { return nil }
        let raw = data[data.index(data.startIndex, offsetBy: 2)..<data.index(data.endIndex, offsetBy: -4)]
        let capacity = max(raw.count * 16, 256 * 1024)
        var out = Data(count: capacity)
        let written = out.withUnsafeMutableBytes { dst -> Int in
            raw.withUnsafeBytes { src -> Int in
                guard let dstPtr = dst.bindMemory(to: UInt8.self).baseAddress,
                      let srcPtr = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(dstPtr, capacity, srcPtr, raw.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0 else { return nil }
        return out.prefix(written)
    }
}
