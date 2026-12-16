import Foundation

// MARK: - 通用 CMS（苹果CMS / TVBox type 0/1 API）JSON 解析

enum GenericCMS {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 16
        config.timeoutIntervalForResource = 26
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

    private static func clean(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func get(_ api: String, params: [String: String]) async throws -> [String: Any] {
        var urlString = api.trimmingCharacters(in: .whitespacesAndNewlines)
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.~")
        let query = params.filter { !$0.value.isEmpty }.map {
            "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0.value)"
        }.joined(separator: "&")
        if !query.isEmpty {
            urlString += (urlString.contains("?") ? "&" : "?") + query
        }
        guard let url = URL(string: urlString) else { throw AnimeError.message("源接口地址无效") }
        var request = URLRequest(url: url)
        request.timeoutInterval = 16
        request.setValue(AnimeAPI.ua, forHTTPHeaderField: "User-Agent")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw AnimeError.message("请求源接口失败：\(error.localizedDescription)")
        }
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw AnimeError.message("源接口返回 HTTP \(http.statusCode)")
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AnimeError.message("该源返回的不是 JSON 接口（可能是 JS / PY 爬虫源，仅支持在订阅管理中展示配置）")
        }
        return obj
    }

    static func categories(api: String) async throws -> [AnimeChannel] {
        var obj = try? await get(api, params: ["ac": "list"])
        var classArr = obj?["class"] as? [[String: Any]] ?? []
        if classArr.isEmpty {
            obj = try await get(api, params: [:])
            classArr = obj?["class"] as? [[String: Any]] ?? []
        }
        return classArr.compactMap { row -> AnimeChannel? in
            let id = str(row["type_id"])
            let name = str(row["type_name"])
            guard !id.isEmpty || !name.isEmpty else { return nil }
            return AnimeChannel(id: id.isEmpty ? name : id, name: name.isEmpty ? id : name, types: [], areas: [], years: [])
        }
    }

    private static func parseItem(_ row: [String: Any], cid: String) -> AnimeItem? {
        let id = str(row["vod_id"])
        guard !id.isEmpty else { return nil }
        return AnimeItem(id: id,
                         name: str(row["vod_name"]),
                         pic: str(row["vod_pic"]),
                         remark: str(row["vod_remarks"]),
                         year: str(row["vod_year"]),
                         area: str(row["vod_area"]),
                         cid: cid)
    }

    static func videos(api: String, tid: String, page: Int) async throws -> (items: [AnimeItem], total: Int) {
        var obj = try await get(api, params: ["ac": "videolist", "t": tid, "pg": String(page)])
        var list = obj["list"] as? [[String: Any]] ?? []
        if list.isEmpty {
            obj = try await get(api, params: ["ac": "detail", "t": tid, "pg": String(page)])
            list = obj["list"] as? [[String: Any]] ?? []
        }
        let items = list.compactMap { parseItem($0, cid: tid) }
        return (items, max(int(obj["total"]), items.count))
    }

    static func search(api: String, key: String, page: Int) async throws -> [AnimeItem] {
        let obj = try await get(api, params: ["ac": "videolist", "wd": key, "pg": String(page)])
        let list = obj["list"] as? [[String: Any]] ?? []
        return list.compactMap { parseItem($0, cid: "") }
    }

    static func detail(api: String, id: String) async throws -> AnimeDetail {
        var obj = try? await get(api, params: ["ac": "videolist", "ids": id])
        var list = obj?["list"] as? [[String: Any]] ?? []
        if list.isEmpty {
            let obj2 = try await get(api, params: ["ac": "detail", "ids": id])
            list = obj2["list"] as? [[String: Any]] ?? []
        }
        guard let row = list.first else { throw AnimeError.message("未找到该影片详情") }

        let fromNames = str(row["vod_play_from"]).components(separatedBy: "$$$")
        let groups = str(row["vod_play_url"]).components(separatedBy: "$$$")
        var parts: [AnimePart] = []
        for (index, group) in groups.enumerated() {
            let rawEps = group.components(separatedBy: "#").filter { !$0.isEmpty }
            var titles: [String] = []
            var urls: [String] = []
            for ep in rawEps {
                let comps = ep.components(separatedBy: "$")
                if comps.count >= 2 {
                    let title = comps[0].isEmpty ? "第\(titles.count + 1)集" : comps[0]
                    let link = comps[1]
                    let full = link.hasPrefix("http") ? link : (link.hasPrefix("//") ? "https:" + link : link)
                    if full.hasPrefix("http") {
                        titles.append(title)
                        urls.append(full)
                    }
                } else if ep.hasPrefix("http") {
                    titles.append("第\(titles.count + 1)集")
                    urls.append(ep)
                }
            }
            guard !titles.isEmpty else { continue }
            let name = index < fromNames.count && !fromNames[index].isEmpty ? fromNames[index] : "线路\(index + 1)"
            parts.append(AnimePart(play: "g\(index)", playZh: name, episodes: titles, directURLs: urls))
        }
        return AnimeDetail(id: id,
                           name: str(row["vod_name"]),
                           pic: str(row["vod_pic"]),
                           year: str(row["vod_year"]),
                           area: str(row["vod_area"]),
                           remark: str(row["vod_remarks"]),
                           actor: str(row["vod_actor"]),
                           director: str(row["vod_director"]),
                           content: clean(str(row["vod_content"])),
                           parts: parts)
    }
}

// MARK: - 当前源路由（内置 Comic City 源 / TVBox 订阅源）

enum ContentService {
    static var store: SubscriptionStore { SubscriptionStore.shared }

    static var activeSite: TVBoxSite? { store.activeSite }

    static var isBuiltin: Bool { activeSite?.isBuiltin ?? true }

    static func categories() async throws -> [AnimeChannel] {
        guard let site = activeSite, !site.isBuiltin else {
            return try await AnimeAPI.channels()
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源：可在「设置 → 订阅管理」查看配置，客户端暂不支持执行 \(site.kindLabel) 脚本")
        }
        return try await GenericCMS.categories(api: site.api)
    }

    static func videos(channel: String, page: Int, filters: AnimeFilters) async throws -> (items: [AnimeItem], total: Int) {
        guard let site = activeSite, !site.isBuiltin else {
            return try await AnimeAPI.videos(channel: channel, page: page, filters: filters)
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源，暂不支持直接播放")
        }
        return try await GenericCMS.videos(api: site.api, tid: channel, page: page)
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        guard let site = activeSite, !site.isBuiltin else {
            return try await AnimeAPI.search(key: key, page: page)
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源，暂不支持搜索")
        }
        return try await GenericCMS.search(api: site.api, key: key, page: page)
    }

    static func detail(id: String) async throws -> AnimeDetail {
        guard let site = activeSite, !site.isBuiltin else {
            return try await AnimeAPI.detail(id: id)
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源，暂不支持直接播放")
        }
        return try await GenericCMS.detail(api: site.api, id: id)
    }

    static func buildSources(detail: AnimeDetail) async -> [AnimeSource] {
        if detail.parts.contains(where: { !$0.directURLs.isEmpty }) {
            return detail.parts.map { part in
                AnimeSource(id: part.play, name: part.playZh, play: part.play, quality: "", episodes: part.episodes, directURLs: part.directURLs)
            }
        }
        return await AnimeAPI.buildSources(detail: detail)
    }
}
