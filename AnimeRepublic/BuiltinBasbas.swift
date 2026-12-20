import Foundation

/// 第四个内置源：basbas 影视（由 basbas.js 规则原生移植）
enum BuiltinBasbas {
    private static let apiBase = "https://app.api.basbas.cc"
    private static let wechatUA = "Mozilla/5.0 (Linux; Android 13; M2012K11AC Build/TKQ1.221114.001; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/126.0.6478.188 Mobile Safari/537.36 XWEB/1260097 MMWEBSDK/20240501 MMWEBID/9272 MicroMessenger/8.0.50.2701(0x280032AF) WeChat/arm64 Weixin NetType/WIFI Language/zh_CN ABI/arm64"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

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

    private static func scoreText(_ any: Any?) -> String {
        var value: Double?
        if let n = any as? NSNumber { value = n.doubleValue }
        else if let s = any as? String { value = Double(s) }
        guard let v = value, v > 0, v.isFinite else { return "" }
        let rounded = (v * 10).rounded() / 10
        return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), rounded)
    }

    private static func fetch(_ path: String) async throws -> [String: Any] {
        guard let url = URL(string: AnimeURL.encode(apiBase + path)) else {
            throw AnimeError.message("Basbas 接口地址无效")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue(wechatUA, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                throw AnimeError.message("Basbas 返回 HTTP \(http.statusCode)")
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw AnimeError.message("Basbas 返回数据格式异常")
            }
            return obj
        } catch let e as AnimeError {
            throw e
        } catch {
            throw AnimeError.message("Basbas 请求失败：\(error.localizedDescription)")
        }
    }

    private static func parseRows(_ root: [String: Any], cid: String) -> [AnimeItem] {
        let data = root["data"] as? [String: Any] ?? [:]
        let rows = data["list"] as? [[String: Any]] ?? root["list"] as? [[String: Any]] ?? []
        return rows.compactMap { row in
            let id = str(row["vid"]).isEmpty ? str(row["id"]) : str(row["vid"])
            guard !id.isEmpty else { return nil }
            return AnimeItem(id: id,
                             name: str(row["title"]).isEmpty ? str(row["name"]) : str(row["title"]),
                             pic: str(row["thumb"]).isEmpty ? str(row["pic"]) : str(row["thumb"]),
                             remark: str(row["describe"]).isEmpty ? str(row["cat_name"]) : str(row["describe"]),
                             year: str(row["year"]),
                             area: str(row["city_name"]),
                             cid: cid)
        }
    }

    static func categories() -> [AnimeChannel] {
        [
            AnimeChannel(id: "1", name: "كىنو", types: [], areas: [], years: []),
            AnimeChannel(id: "2", name: "قىسىملىق", types: [], areas: [], years: []),
            AnimeChannel(id: "3", name: "كارتون", types: [], areas: [], years: []),
            AnimeChannel(id: "10", name: "پىروگىرامما", types: [], areas: [], years: []),
            AnimeChannel(id: "5", name: "ناخشا", types: [], areas: [], years: [])
        ]
    }

    static func videos(channel: String, page: Int, filters: AnimeFilters) async throws -> (items: [AnimeItem], total: Int) {
        let type = channel.isEmpty ? "1" : channel
        let pg = max(1, page)
        var path = "/api.php/app_tv_v1/Video/video_movie_list?page=\(pg)&type=\(type)"
        if !filters.area.isEmpty { path += "&city_id=\(filters.area)" }
        if !filters.type.isEmpty { path += "&cat_id=\(filters.type)" }
        if !filters.year.isEmpty { path += "&year=\(filters.year)" }
        let root = try await fetch(path)
        let items = parseRows(root, cid: type)
        let data = root["data"] as? [String: Any] ?? [:]
        let explicit = max(int(data["total"]), int(root["total"]))
        let total = max(explicit, items.count >= 10 ? pg * items.count + items.count : items.count)
        return (items, total)
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        let wd = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wd.isEmpty else { return [] }
        let pg = max(1, page)
        let encoded = wd.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? wd
        let root = try await fetch("/api.php/app_let_v1/Video/video_search?search=\(encoded)&limit=&page=\(pg)")
        return parseRows(root, cid: "")
    }

    static func detail(id: String) async throws -> AnimeDetail {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id
        let root = try await fetch("/api.php/app_tv_v1/Video/video_read_detail?id=\(encodedId)")
        let data = root["data"] as? [String: Any] ?? [:]
        guard let view = data["view"] as? [String: Any], !view.isEmpty else {
            throw AnimeError.message("Basbas 详情获取失败")
        }
        let childList = view["child_list"] as? [[String: Any]] ?? []
        let multi = childList.count > 1
        var titles: [String] = []
        var urls: [String] = []
        for (i, row) in childList.enumerated() {
            var url = str(row["url"])
            guard !url.isEmpty else { continue }
            if !url.contains("https"), url.hasPrefix("wxv") {
                url = "https://test.xaklat.cn/play.php?url=" + url
            }
            let idx = int(row["index"])
            let title: String
            if !multi {
                title = "HD"
            } else if idx > 0 {
                title = "第\(idx)集"
            } else {
                title = "第\(i + 1)集"
            }
            titles.append(title)
            urls.append(url)
        }
        let parts: [AnimePart] = titles.isEmpty ? [] : [
            AnimePart(play: "basbas", playZh: str(view["cat_name"]).isEmpty ? "线路1" : str(view["cat_name"]),
                      episodes: titles, directURLs: urls)
        ]
        return AnimeDetail(id: str(view["id"]).isEmpty ? id : str(view["id"]),
                           name: str(view["title"]),
                           pic: str(view["thumb"]),
                           year: str(view["age_name"]),
                           area: str(view["city_name"]),
                           remark: str(view["cat_name"]),
                           actor: "",
                           director: "",
                           content: str(view["content"]),
                           parts: parts,
                           score: scoreText(view["score"]))
    }
}
