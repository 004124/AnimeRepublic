import Foundation

/// 第八个内置源：Sinzar 维语影视（由 sinzar.php 原生移植）
enum BuiltinSinzar {
    static let host = "https://sinzar.eotor.net"
    static let staticHost = "https://sinzar-static.eotor.cn"
    static let token = "eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiJ9.eyJpc3MiOiJzaW56YXIuYXBwIiwianRpIjoiYXBwOjQxOTQxMjUiLCJpYXQiOjE3OTc4NjE5MjIuMjY0NDUzLCJuYmYiOjE3OTc4NjE5MjIuMjY0NDUzLCJleHAiOjE4MDU3MjQzMjIuMjY0NDUzLCJzdWIiOiJmMDE1ODgwZGFmYTNjNDJhMTJmMThkN2JjYTllYzk5NCIsInN0b3JlIjoiYXBwIiwidXNlciI6eyJpZCI6NDE5NDEyNSwibmFtZSI6IkphY2siLCJhdmF0YXIiOiIvc3pVcGxvYWQvYXZhdGFyLzIwMjYwNjI1LzNiNzE0Nzg1MDk1YzQ5NTY5NmU4YjY1MmU2YWU0MmM4MDI4OTcwMjAucG5nIiwic2V4IjowLCJ0b2tlbiI6IiIsInBob25lIjoiIiwicnVsZSI6MywiamluY2FuIjowLCJpc19pbnNwZWN0b3IiOjAsImlzX3RlbXBvcmFyeSI6MCwicmVndGltZSI6IjE3NzUxNDA3MzUiLCJsZXZlbF9zY29yZSI6MCwibGFzdF9yZWdpb24iOiLkuK3lm7186L695a6BfOWkp-i_nnzkuK3lsbEiLCJsYXN0X2lwIjoiMTc1LjE2Mi42My4xMjkiLCJtc2dfbGFzdF9yZWFkX3RpbWUiOjE3OTc4MzE5NTIsIm1vYmlsZSI6IjE5MDQyOTU5OTQyIn19.C5qdOHMEVlFDJMa29M0qIOFQsFpWNwMia2AfpOj-b0DqTcR_UEIkL9n-kyDhZWOy_8lqH2UGxh--cjUENeOFPAWnvnO3ufppZq3x5a9wY5cZhi4tOQTUmWKs-qJD7FHtH1eH4hsC2Z66mFuh-yAwWyvXqypIfWPf8SoVjGq4USCHyiHsHP3syfRLScyLuJOU9ht3Z6PutWfIxwkfMvSjFVvlMmVA1_gLcFdpLjC2UU_W8hcuxVeZ9-5zn1D2jbJNn9DYrJUBDz_WXGwwtnmgUO-5k57BPa4yXuKZePMXaI0e89bgp-TftvPMFMaVSOz4Gfp5FuHooaKl1feTTl48NQ"
    static let appKey = "1daa2203982fd2150cff24c49fa385f8"
    static let xorKey = "d02fb5f75d83464f76067d55f59b7001"
    static let b64Std = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/="
    static let b64Cus = "NMvwQf3HYpDu9USm4zaxiyXFj1orOsBWg5nVEAC70t86TKPlGZekchLRJbqd2I+/="
    static let vodUser = "3325475"
    static let vodAppId = "8554"
    static let ua = "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/135.0.0.0 Mobile Safari/537.36"

    private static let b64Map: [Character: Character] = {
        var map: [Character: Character] = [:]
        let std = Array(b64Std)
        let cus = Array(b64Cus)
        for i in 0..<min(std.count, cus.count) { map[std[i]] = cus[i] }
        return map
    }()

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 35
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    private static func baseHeaders(lang: String = "ug") -> [String: String] {
        [
            "token": token,
            "lang": lang,
            "x-appid": "20210625",
            "api-version": "v2",
            "version": "1500",
            "terminal": "mini",
            "X-Forwarded-For": "223.116.172.100",
            "X-Real-IP": "223.116.172.100",
            "User-Agent": ua,
            "Accept": "application/json, text/plain, */*"
        ]
    }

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

    private static func truthy(_ any: Any?) -> Bool {
        if let b = any as? Bool { return b }
        if let n = any as? NSNumber { return n.boolValue }
        if let s = any as? String { return s == "1" || s.lowercased() == "true" }
        return false
    }

    private static func md5(_ s: String) -> String { AnimeCrypto.md5Hex(s) }

    private static func customBase64(_ text: String) -> String {
        let standard = Data(text.utf8).base64EncodedString()
        return String(standard.map { b64Map[$0] ?? $0 })
    }

    private static func decryptData(_ enc: String) -> Any? {
        guard let raw = Data(base64Encoded: enc, options: .ignoreUnknownCharacters) else { return nil }
        let keyBytes = Array(xorKey.utf8)
        guard !keyBytes.isEmpty else { return nil }
        var out = [UInt8]()
        out.reserveCapacity(raw.count)
        let bytes = [UInt8](raw)
        for i in 0..<bytes.count {
            out.append(bytes[i] ^ keyBytes[i % keyBytes.count])
        }
        let data = Data(out)
        return try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    private static func decodeResponse(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8),
              var obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if truthy(obj["isJiami"]), let enc = obj["data"] as? String, !enc.isEmpty {
            if let decoded = decryptData(enc) {
                obj["data"] = decoded
            }
        }
        return obj
    }

    private static func request(method: String, path: String, body: String? = nil, json: Bool = false, extraHeaders: [String: String] = [:]) async -> [String: Any]? {
        guard let url = URL(string: host + path) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        for (k, v) in baseHeaders() { req.setValue(v, forHTTPHeaderField: k) }
        for (k, v) in extraHeaders { req.setValue(v, forHTTPHeaderField: k) }
        if let body {
            req.httpBody = body.data(using: .utf8)
            req.setValue(json ? "application/json" : "application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        guard let (data, _) = try? await session.data(for: req) else { return nil }
        let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        return decodeResponse(text)
    }

    private static func get(_ path: String) async -> [String: Any]? {
        await request(method: "GET", path: path)
    }

    private static func postForm(_ path: String, form: String) async -> [String: Any]? {
        await request(method: "POST", path: path, body: form)
    }

    private static func formValue(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    // MARK: - 播放签名

    private static func videoKey(_ movieId: String) -> String {
        var p: [String: String] = [
            "ter": "mini",
            "version": "2002",
            "mid": movieId,
            "user": vodUser,
            "appId": vodAppId,
            "timeStamp": String(Int(Date().timeIntervalSince1970))
        ]
        let sorted = p.keys.sorted()
        let parts = sorted.compactMap { k -> String? in
            guard let v = p[k], !v.isEmpty else { return nil }
            return "\(k)=\(v)"
        }
        p["sign"] = md5(parts.joined(separator: "&") + "&appKey=" + appKey)

        func json(_ dict: [String: String]) -> String {
            guard let data = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys, .withoutEscapingSlashes]),
                  let s = String(data: data, encoding: .utf8) else { return "{}" }
            return s
        }
        let js = json(p)
        p["iv"] = customBase64(md5(js))
        return customBase64(json(p))
    }

    private static let playCacheLock = NSLock()
    private static var playCache: [String: (time: Double, url: String)] = [:]

    /// getUrlV2 → 播放直链；从最高画质开始尝试，失败自动降档
    static func resolvePlayURL(movieID: String, setIndex: Int, preferredQuality: String = "") async throws -> String {
        let cacheKey = "\(movieID)#\(setIndex)"
        playCacheLock.lock()
        if let hit = playCache[cacheKey], Date().timeIntervalSince1970 - hit.time < 240 {
            playCacheLock.unlock()
            return hit.url
        }
        playCacheLock.unlock()

        var qualities: [String] = []
        let want = preferredQuality.trimmingCharacters(in: .whitespacesAndNewlines)
        if !want.isEmpty { qualities.append(want.uppercased()) }
        for q in ["2160P", "1440P", "2K", "1080P", "720P", "480P", "360P", ""] where !qualities.contains(q) {
            qualities.append(q)
        }
        let key = videoKey(movieID)
        let serial = "web_client_\(Int(Date().timeIntervalSince1970 * 1000))"
        var previewURL = ""
        for q in qualities {
            let payload: [String: Any] = [
                "movie_id": Int(movieID) ?? 0,
                "set_index": setIndex,
                "quality": q,
                "key": key
            ]
            guard let bodyData = try? JSONSerialization.data(withJSONObject: payload),
                  let body = String(data: bodyData, encoding: .utf8) else { continue }
            guard let j = await request(method: "POST", path: "/api/MovieController/getUrlV2", body: body, json: true,
                                       extraHeaders: ["project": "1", "serial-id": serial, "terminal": "app"]),
                  int(j["code"]) == 1,
                  let d = j["data"] as? [String: Any],
                  let u = d["url"] as? String, !u.isEmpty else { continue }
            // 非 VIP 画质会返回 5 分钟试看 /clip.mp4，跳过继续尝试可完整播放的画质
            if u.contains("/clip.mp4") || u.contains("clip.mp4?") {
                if previewURL.isEmpty { previewURL = u }
                continue
            }
            playCacheLock.lock()
            playCache[cacheKey] = (Date().timeIntervalSince1970, u)
            playCacheLock.unlock()
            return u
        }
        if !previewURL.isEmpty { return previewURL }
        throw AnimeError.message("Sinzar 播放地址获取失败")
    }

    // MARK: - 图片 / 集数备注

    static func pic(_ p: String) -> String {
        let s = p.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        if s.hasPrefix("http") { return s }
        return staticHost + (s.hasPrefix("/") ? s : "/" + s)
    }

    private static func setRemark(_ cur: Int, _ maxSet: Int, _ isFinish: Bool) -> String {
        if maxSet <= 1 { return "" }
        if isFinish || cur <= 0 || cur >= maxSet { return "\(maxSet) قىسىم" }
        return "\(cur)/\(maxSet) قىسىم"
    }

    private static func mapItem(_ m: [String: Any]) -> AnimeItem? {
        let id = str(m["id"])
        guard !id.isEmpty else { return nil }
        var rem: [String] = []
        if truthy(m["is_toplam"]) { rem.append("توپلام") }
        let sr = setRemark(int(m["cur_set"]), int(m["max_set"]), truthy(m["is_finish"]))
        if !sr.isEmpty { rem.append(sr) }
        let score = str(m["score"])
        if !score.isEmpty && score != "0" && score != "0.0" { rem.append("评分\(score)") }
        return AnimeItem(id: id,
                         name: str(m["name"]),
                         pic: pic(str(m["v_pos"])),
                         remark: rem.joined(separator: " · "),
                         year: "",
                         area: "",
                         cid: "")
    }

    // MARK: - 动态筛选（缓存 10 分钟）

    private static let filterLock = NSLock()
    private static var filterCacheTime: Double = 0
    private static var cachedAreas: [String] = []
    private static var cachedTypes: [String] = []
    private static var cachedYears: [String] = []
    private static var areaIDs: [String: String] = [:]
    private static var typeIDs: [String: String] = [:]
    private static var yearIDs: [String: String] = [:]

    private static func parseFilterGroup(_ group: Any?) -> [(name: String, id: String)] {
        guard let arr = group as? [[String: Any]] else { return [] }
        var out: [(String, String)] = []
        var seen = Set<String>()
        for tag in arr {
            let v = str(tag["id"])
            let n = str(tag["name"]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !v.isEmpty, !v.hasPrefix("-"), !n.isEmpty else { continue }
            if n == "بارلىق" || n == "ھەممە" { continue }
            guard seen.insert(n).inserted else { continue }
            out.append((n, v))
        }
        return out
    }

    private static func loadFilters(force: Bool = false) async {
        let now = Date().timeIntervalSince1970
        filterLock.lock()
        let fresh = now - filterCacheTime < 600 && !cachedAreas.isEmpty
        filterLock.unlock()
        if fresh && !force { return }

        guard let j = await get("/api/index/filterMovieV5?page=1&type=1"),
              let d = j["data"] as? [String: Any],
              let groups = d["filter_data"] as? [Any] else { return }
        let areas = groups.count > 0 ? parseFilterGroup(groups[0]) : []
        let types = groups.count > 1 ? parseFilterGroup(groups[1]) : []
        let years = groups.count > 2 ? parseFilterGroup(groups[2]) : []
        filterLock.lock()
        cachedAreas = areas.map { $0.name }
        cachedTypes = types.map { $0.name }
        cachedYears = years.map { $0.name }
        areaIDs = Dictionary(areas.map { ($0.name, $0.id) }, uniquingKeysWith: { a, _ in a })
        typeIDs = Dictionary(types.map { ($0.name, $0.id) }, uniquingKeysWith: { a, _ in a })
        yearIDs = Dictionary(years.map { ($0.name, $0.id) }, uniquingKeysWith: { a, _ in a })
        filterCacheTime = Date().timeIntervalSince1970
        filterLock.unlock()
    }

    private static func filterSnapshot() -> (areas: [String], types: [String], years: [String]) {
        filterLock.lock()
        defer { filterLock.unlock() }
        return (cachedAreas, cachedTypes, cachedYears)
    }

    private static func filterValue(_ value: String, kind: String) -> String {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return "" }
        if v.allSatisfy({ $0.isNumber }) { return v }
        filterLock.lock()
        defer { filterLock.unlock() }
        switch kind {
        case "area": return areaIDs[v] ?? ""
        case "type": return typeIDs[v] ?? ""
        default: return yearIDs[v] ?? ""
        }
    }

    // MARK: - 对外接口

    static func categories() async throws -> [AnimeChannel] {
        await loadFilters()
        let f = filterSnapshot()
        let channels: [(String, String)] = [
            ("1", "电影"),
            ("2", "电视剧"),
            ("3", "综艺"),
            ("4", "动漫"),
            ("5", "短剧"),
            ("coll", "合集")
        ]
        return channels.map { id, name in
            AnimeChannel(id: id, name: name, types: f.types, areas: f.areas, years: f.years)
        }
    }

    static func videos(channel: String, page: Int, filters: AnimeFilters) async throws -> (items: [AnimeItem], total: Int) {
        let pg = max(1, page)
        let type = channel.isEmpty ? "1" : channel
        var qs = "page=\(pg)"
        if type == "coll" {
            qs += "&tag_type_5=171"
        } else {
            let valid = ["1", "2", "3", "4", "5"].contains(type) ? type : "1"
            qs += "&type=\(valid)"
        }
        let f1 = filterValue(filters.area, kind: "area")
        let f2 = filterValue(filters.type, kind: "type")
        let f3 = filterValue(filters.year, kind: "year")
        if !f1.isEmpty { qs += "&tag_type_1=\(f1)" }
        if !f2.isEmpty { qs += "&tag_type_2=\(f2)" }
        if !f3.isEmpty { qs += "&tag_type_3=\(f3)" }

        guard let j = await get("/api/index/filterMovieV5?" + qs),
              let d = j["data"] as? [String: Any],
              let listObj = d["list"] as? [String: Any],
              let rows = listObj["data"] as? [[String: Any]] else {
            return ([], 0)
        }
        let items = rows.compactMap { mapItem($0) }
        let total = max(int(listObj["total"]), items.count)
        return (items, total)
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        let wd = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wd.isEmpty else { return [] }
        let pg = max(1, page)
        guard let j = await postForm("/api/index/searchV2", form: "text=\(formValue(wd))&list_page=\(pg)"),
              let outer = j["data"] as? [String: Any],
              let inner = outer["data"] as? [String: Any],
              let rows = inner["data"] as? [[String: Any]] else {
            return []
        }
        var out: [AnimeItem] = []
        var actorExpanded = false
        for m in rows {
            if int(m["data_type"]) == 9 {
                if !actorExpanded && pg == 1, let detail = m["detail"] as? String, !detail.isEmpty {
                    actorExpanded = true
                    let films = extractGuillemetNames(detail)
                    let actorName = str(m["name"]).trimmingCharacters(in: .whitespacesAndNewlines)
                    for film in films.prefix(3) {
                        guard let jr = await postForm("/api/index/searchV2", form: "text=\(formValue(film))&list_page=1"),
                              let o = jr["data"] as? [String: Any],
                              let i2 = o["data"] as? [String: Any],
                              let r2 = i2["data"] as? [[String: Any]] else { continue }
                        for r in r2 {
                            if int(r["data_type"]) == 9 { continue }
                            let nm = str(r["name"]).trimmingCharacters(in: .whitespacesAndNewlines)
                            if nm == film.trimmingCharacters(in: .whitespacesAndNewlines), var it = mapItem(r) {
                                let extra = "ئارتىس: \(actorName)"
                                it.remark = it.remark.isEmpty ? extra : it.remark + " · " + extra
                                out.append(it)
                                break
                            }
                        }
                    }
                }
                continue
            }
            if let it = mapItem(m) { out.append(it) }
        }
        return out
    }

    private static func extractGuillemetNames(_ text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "«([^»]+)»", options: []) else { return [] }
        let ns = text as NSString
        var names: [String] = []
        var seen = Set<String>()
        for m in regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) where m.numberOfRanges > 1 {
            let v = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty && seen.insert(v).inserted { names.append(v) }
        }
        return names
    }

    private static func isCollection(_ d: [String: Any]) -> Bool {
        let name = str(d["name"])
        if name.contains("توپلام") { return true }
        if truthy(d["is_toplam"]) { return true }
        if let tags = d["tags5_text_list"] as? [Any] {
            for t in tags {
                if let s = t as? String, s.contains("توپلام") { return true }
            }
        }
        return false
    }

    private static func contentText(_ d: [String: Any]) -> String {
        var content = ""
        for key in ["detail", "intro"] {
            if let v = d[key] as? String, !v.isEmpty, !v.hasPrefix("http") {
                content = v
                break
            }
        }
        if let actors = d["actors"] as? [[String: Any]] {
            var names: [String] = []
            for a in actors {
                if let n = a["name"] as? String, !n.isEmpty { names.append(n) }
                if names.count >= 8 { break }
            }
            if !names.isEmpty {
                content += (content.isEmpty ? "" : "\n\n") + "ئارتىسلار: " + names.joined(separator: "، ")
            }
        }
        return content
    }

    static func detail(id: String) async throws -> AnimeDetail {
        let mid = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !mid.isEmpty, mid.allSatisfy({ $0.isNumber }) else {
            throw AnimeError.message("Sinzar 影片 id 不合法")
        }
        guard let j = await postForm("/api/MovieController/getDetailV5", form: "id=\(mid)"),
              int(j["code"]) == 1,
              let d = j["data"] as? [String: Any], !d.isEmpty else {
            throw AnimeError.message("Sinzar 详情获取失败")
        }
        let name = str(d["name"])
        let picURL = pic(str(d["v_pos"]))

        var turParts: [String] = []
        let catInfos = str(d["cat_infos"])
        if !catInfos.isEmpty { turParts.append(catInfos) }
        let score = str(d["score"])
        if !score.isEmpty && score != "0" && score != "0.0" { turParts.append("评分\(score)") }
        let sr = setRemark(int(d["cur_set"]), int(d["max_set"]), truthy(d["is_finish"]))
        if !sr.isEmpty { turParts.append(sr) }

        var episodes: [String] = []
        var urls: [String] = []
        var coll = isCollection(d)
        if coll {
            if let rc = await postForm("/api/MovieController/getCollectionV4", form: "id=\(mid)"),
               int(rc["code"]) == 1,
               let cd = rc["data"] as? [String: Any],
               let seasons = cd["child"] as? [[String: Any]], !seasons.isEmpty {
                for season in seasons {
                    guard let movies = season["data"] as? [[String: Any]] else { continue }
                    for mv in movies {
                        let mvID = str(mv["id"])
                        guard !mvID.isEmpty else { continue }
                        let mname = str(mv["name"]).isEmpty ? "كىنو \(mvID)" : str(mv["name"])
                        let cur = int(mv["cur_set"])
                        let maxSet = int(mv["max_set"])
                        let ms = cur > 0 ? cur : (maxSet > 0 ? maxSet : 1)
                        if ms <= 1 {
                            episodes.append(mname)
                            urls.append("sinzar://\(mvID)/1")
                        } else {
                            for si in 1...ms {
                                episodes.append("\(mname) \(si)-قىسىم")
                                urls.append("sinzar://\(mvID)/\(si)")
                            }
                        }
                    }
                }
            } else {
                coll = false
            }
        }
        if !coll {
            var cnt = 0
            if let setList = d["set_list"] as? [[String: Any]], !setList.isEmpty {
                cnt = setList.count
            } else if int(d["cur_set"]) > 0 {
                cnt = int(d["cur_set"])
            } else if int(d["max_set"]) > 0 {
                cnt = int(d["max_set"])
            }
            if cnt <= 1 {
                episodes = ["فىلىم"]
                urls = ["sinzar://\(mid)/1"]
            } else {
                for si in 1...cnt {
                    episodes.append("\(si)-قىسىم")
                    urls.append("sinzar://\(mid)/\(si)")
                }
            }
        }

        let year = str(d["year_text"])
        let parts: [AnimePart] = episodes.isEmpty ? [] : [
            AnimePart(play: "sinzar", playZh: "Sinzar · 最高画质", episodes: episodes, directURLs: urls)
        ]
        return AnimeDetail(id: mid, name: name, pic: picURL, year: year, area: "", remark: turParts.joined(separator: " · "),
                           actor: "", director: "", content: contentText(d), parts: parts, score: score)
    }
}
