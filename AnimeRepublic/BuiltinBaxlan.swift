import Foundation

/// 内置源 2：Baxlan 影视（由 baxlan.php 移植为原生 Swift 实现）
/// 上游：http://uniapi.baxlan.top/api/v1（POST JSON，需 X-App-Sign 请求头）
enum BuiltinBaxlan {
    static let apiBase = "http://uniapi.baxlan.top/api/v1"
    static let ua = "Mozilla/5.0 (Linux; Android 16; PLK110 Build/BP2A.250605.015; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/138.0.7204.179 Mobile Safari/537.36 uni-app Html5Plus/1.0 (Immersed/40.285713)"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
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

    /// 评分统一格式化为 1 位小数，避免 JSON 浮点数显示成 9.1999999 / 9.30000000
    private static func scoreText(_ any: Any?) -> String {
        var value: Double?
        if let n = any as? NSNumber { value = n.doubleValue }
        else if let s = any as? String { value = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard let v = value, v > 0, v.isFinite else { return "" }
        let rounded = (v * 10).rounded() / 10
        return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), rounded)
    }

    static let fallbackIntro = "该影片由第三方公开网站收集并展示，本软件不存储，不参与，不传播工作，影片仅供在本地观看和鉴赏使用 安装软件24小时内删除 若有违规自行承担一切后果 若有侵权请联系GreasyTV删除相关影片 特此声明！"

    private static let typeNames: [String: String] = [
        "MOVIE": "电影", "TV": "剧集", "COMIC": "动漫", "VARIETY": "综艺", "MV": "MV"
    ]
    private static let regionNames: [String: String] = [
        "CHN": "中国", "IN": "印度", "USA": "欧美", "Korea": "日韩", "ROK": "日韩", "Thailand": "泰国", "OTHER": "其他"
    ]

    private static func post(_ ep: String, _ body: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: apiBase + "/" + ep) else { throw AnimeError.message("Baxlan 接口地址无效") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("new-version-sign-2026", forHTTPHeaderField: "X-App-Sign")
        request.setValue("http://uniapi.baxlan.top", forHTTPHeaderField: "Referer")
        request.setValue(ua, forHTTPHeaderField: "User-Agent")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw AnimeError.message("Baxlan 网络错误：\(error.localizedDescription)")
        }
        let http = (response as? HTTPURLResponse)?.statusCode ?? 0
        let raw = String(data: data, encoding: .utf8) ?? ""
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AnimeError.message("Baxlan 上游不可用 HTTP \(http)" + (raw.isEmpty ? " / 空响应" : " / 非 JSON"))
        }
        if let code = json["code"] as? NSNumber, code.intValue != 200 {
            throw AnimeError.message((json["msg"] as? String) ?? "Baxlan 上游返回错误 \(code.intValue)")
        }
        return json
    }

    // MARK: 分类

    static func categories() -> [AnimeChannel] {
        [
            AnimeChannel(id: "MOVIE", name: "电影", types: [], areas: [], years: []),
            AnimeChannel(id: "TV", name: "剧集", types: [], areas: [], years: []),
            AnimeChannel(id: "COMIC", name: "动漫", types: [], areas: [], years: []),
            AnimeChannel(id: "VARIETY", name: "综艺", types: [], areas: [], years: []),
            AnimeChannel(id: "MV", name: "MV", types: [], areas: [], years: [])
        ]
    }

    // MARK: 列表 / 搜索

    private static func item(_ m: [String: Any]) -> AnimeItem? {
        let id = str(m["id"])
        guard !id.isEmpty else { return nil }
        var rem: [String] = []
        let typeLabel = str(m["type_str"]).isEmpty ? (typeNames[str(m["type"])] ?? "") : str(m["type_str"])
        if !typeLabel.isEmpty { rem.append(typeLabel) }
        if let cat = m["category_name"] as? [String: Any] {
            let cn = str(cat["name"])
            if !cn.isEmpty { rem.append(cn) }
        }
        let regionLabel = str(m["region_str"]).isEmpty ? (regionNames[str(m["region"])] ?? "") : str(m["region_str"])
        if !regionLabel.isEmpty { rem.append(regionLabel) }
        return AnimeItem(id: id,
                         name: str(m["title"]),
                         pic: str(m["thumb"]),
                         remark: rem.joined(separator: " · "),
                         year: str(m["year"]),
                         area: regionLabel,
                         cid: str(m["type"]),
                         score: scoreText(m["score"]))
    }

    private static func query(page: Int, type: String, keyword: String) -> [String: Any] {
        ["page": page, "pageSize": 15, "type": type, "category_id": "0",
         "region": "", "year": "", "keyword": keyword]
    }

    static func videos(channel: String, page: Int) async throws -> (items: [AnimeItem], total: Int) {
        let obj = try await post("movie/list", query(page: page, type: channel, keyword: ""))
        let data = obj["data"] as? [String: Any] ?? [:]
        let list = (data["list"] as? [[String: Any]] ?? []).compactMap { item($0) }
        let total = int(data["total"])
        return (list, max(total, list.count))
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        let obj = try await post("movie/list", query(page: page, type: "", keyword: key))
        let data = obj["data"] as? [String: Any] ?? [:]
        let list = (data["list"] as? [[String: Any]] ?? []).compactMap { item($0) }
        return list
    }

    // MARK: 详情

    static func detail(id: String) async throws -> AnimeDetail {
        let obj = try await post("movie/view", ["movie_id": Int(id) ?? 0])
        guard let d = obj["data"] as? [String: Any], !d.isEmpty else {
            throw AnimeError.message("Baxlan 详情为空")
        }
        let sign = str(d["sign"])
        let rawVideos = d["videoList"] as? [[String: Any]] ?? []
        let vids = rawVideos.sorted { int($0["sort"]) < int($1["sort"]) }
        let multi = vids.count > 1
        var titles: [String] = []
        var urls: [String] = []
        var n = 0
        for v in vids {
            let raw = str(v["url"])
            guard !raw.isEmpty else { continue }
            n += 1
            let vTitle = str(v["title"])
            let label: String
            if multi {
                label = vTitle.isEmpty ? "\(n)-قىسىم" : "\(n)-قىسىم"
            } else {
                label = vTitle.isEmpty ? "فىلىم" : vTitle
            }
            titles.append(label)
            urls.append(raw + sign)
        }
        let parts: [AnimePart] = urls.isEmpty ? [] : [
            AnimePart(play: "baxlan", playZh: "Baxlan", episodes: titles, directURLs: urls)
        ]
        let typeLabel = str(d["type_str"]).isEmpty ? (typeNames[str(d["type"])] ?? "") : str(d["type_str"])
        let regionLabel = str(d["region_str"]).isEmpty ? (regionNames[str(d["region"])] ?? "") : str(d["region_str"])
        let score = scoreText(d["score"])
        let tur = [typeLabel, regionLabel, score.isEmpty ? "" : "评分 \(score)"]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        let intro = str(d["intro"]).trimmingCharacters(in: .whitespacesAndNewlines)
        return AnimeDetail(id: id,
                           name: str(d["title"]),
                           pic: str(d["thumb"]),
                           year: str(d["year"]),
                           area: regionLabel,
                           remark: tur,
                           actor: str(d["actor_list"]),
                           director: "",
                           content: intro.isEmpty ? fallbackIntro : intro,
                           parts: parts,
                           score: score)
    }
}
