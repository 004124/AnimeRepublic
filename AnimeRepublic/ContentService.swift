import Foundation

// MARK: - 通用 TVBox CMS 客户端（支持苹果CMS JSON(type 1) 与 XML(type 0)）

final class CMSXMLNode {
    let name: String
    var attrs: [String: String] = [:]
    var children: [CMSXMLNode] = []
    var text: String = ""

    init(_ name: String) { self.name = name }

    var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    func child(_ name: String) -> CMSXMLNode? {
        children.first { $0.name.lowercased() == name.lowercased() }
    }

    func descendants(_ name: String) -> [CMSXMLNode] {
        var out: [CMSXMLNode] = []
        for c in children {
            if c.name.lowercased() == name.lowercased() { out.append(c) }
            out.append(contentsOf: c.descendants(name))
        }
        return out
    }

    func value(_ name: String) -> String {
        child(name)?.trimmedText ?? ""
    }
}

final class CMSXMLTreeBuilder: NSObject, XMLParserDelegate {
    private var stack: [CMSXMLNode] = []
    private var root: CMSXMLNode?

    static func parse(_ data: Data) -> CMSXMLNode? {
        let builder = CMSXMLTreeBuilder()
        let parser = XMLParser(data: data)
        parser.delegate = builder
        parser.shouldProcessNamespaces = false
        parser.parse()
        return builder.root
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let node = CMSXMLNode(elementName)
        node.attrs = attributeDict
        if let parent = stack.last { parent.children.append(node) } else { root = node }
        stack.append(node)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        if !stack.isEmpty { stack.removeLast() }
    }
}

enum GenericCMS {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 16
        config.timeoutIntervalForResource = 26
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    struct Raw {
        let data: Data
        let text: String
        let status: Int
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

    private static func clean(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 请求

    private static func fetch(_ api: String, _ params: [String: String]) async throws -> Raw {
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

        // 很多 CMS / TVBox 接口会校验 UA（拉取订阅时用 okhttp 才好使），依次尝试 TVBox UA
        let agents = [AnimeAPI.tvboxUA, AnimeAPI.tvboxDalvikUA, AnimeAPI.ua]
        var lastError: Error = AnimeError.message("请求源接口失败")
        for ua in agents {
            var request = URLRequest(url: url)
            request.timeoutInterval = 16
            request.setValue(ua, forHTTPHeaderField: "User-Agent")
            request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
            do {
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 200
                if status >= 400 {
                    lastError = AnimeError.message("源接口返回 HTTP \(status)")
                    continue
                }
                let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    lastError = AnimeError.message("接口返回为空（HTTP \(status)，0 字节，已尝试 TVBox UA）。该源可能是需要 TVBox 客户端环境的爬虫接口（JS/PY/JAR）或缺少 ext 参数，可在订阅管理中查看它的配置。")
                    continue
                }
                if trimmed.contains("非法访问") {
                    lastError = AnimeError.message("接口拒绝访问：\(trimmed.prefix(40))")
                    continue
                }
                if trimmed.hasPrefix("{") || trimmed.hasPrefix("<") {
                    return Raw(data: data, text: text, status: status)
                }
                lastError = AnimeError.message("源接口返回的不是 JSON/XML 数据（\(trimmed.prefix(40))）")
            } catch {
                lastError = AnimeError.message("请求源接口失败：\(error.localizedDescription)")
            }
        }
        throw lastError
    }

    private static func jsonDict(_ raw: Raw) -> [String: Any]? {
        guard let obj = try? JSONSerialization.jsonObject(with: raw.data) as? [String: Any] else { return nil }
        // 兼容 {"code":200,"data":{...}} 这种包一层的返回
        if let wrapper = obj["data"] as? [String: Any],
           obj["list"] == nil, obj["class"] == nil {
            return wrapper
        }
        return obj
    }

    private static func looksLikeXML(_ raw: Raw) -> Bool {
        let t = raw.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("<")
    }

    // MARK: 分类

    static func categories(api: String) async throws -> [AnimeChannel] {
        let raw = try await fetch(api, ["ac": "list"])
        if let obj = jsonDict(raw) {
            var arr = obj["class"] as? [[String: Any]] ?? []
            if arr.isEmpty, let raw2 = try? await fetch(api, [:]), let obj2 = jsonDict(raw2) {
                arr = obj2["class"] as? [[String: Any]] ?? []
            }
            return arr.compactMap { row -> AnimeChannel? in
                let id = str(row["type_id"])
                let name = str(row["type_name"])
                guard !id.isEmpty || !name.isEmpty else { return nil }
                return AnimeChannel(id: id.isEmpty ? name : id, name: name.isEmpty ? id : name, types: [], areas: [], years: [])
            }
        }
        if looksLikeXML(raw), let root = CMSXMLTreeBuilder.parse(raw.data) {
            let tys = root.descendants("ty")
            return tys.compactMap { node -> AnimeChannel? in
                let id = node.attrs["id"] ?? node.value("id")
                let name = node.trimmedText.isEmpty ? node.value("name") : node.trimmedText
                guard !id.isEmpty || !name.isEmpty else { return nil }
                return AnimeChannel(id: id.isEmpty ? name : id, name: name.isEmpty ? id : name, types: [], areas: [], years: [])
            }
        }
        throw AnimeError.message("该源返回的不是 CMS JSON / XML 接口（可能是 JS / PY / JAR 爬虫源，仅支持在订阅管理中展示配置）")
    }

    // MARK: 列表 & 搜索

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

    private static func parseXMLItem(_ node: CMSXMLNode, cid: String) -> AnimeItem? {
        let id = node.value("id")
        guard !id.isEmpty else { return nil }
        return AnimeItem(id: id,
                         name: node.value("name"),
                         pic: node.value("pic"),
                         remark: node.value("note"),
                         year: node.value("year"),
                         area: node.value("area"),
                         cid: cid)
    }

    static func videos(api: String, tid: String, page: Int) async throws -> (items: [AnimeItem], total: Int) {
        let raw = try await fetch(api, ["ac": "videolist", "t": tid, "pg": String(page)])
        if let obj = jsonDict(raw) {
            var list = obj["list"] as? [[String: Any]] ?? []
            var total = int(obj["total"])
            if list.isEmpty, let raw2 = try? await fetch(api, ["ac": "detail", "t": tid, "pg": String(page)]),
               let obj2 = jsonDict(raw2) {
                list = obj2["list"] as? [[String: Any]] ?? []
                total = int(obj2["total"])
            }
            let items = list.compactMap { parseItem($0, cid: tid) }
            return (items, max(total, items.count))
        }
        if looksLikeXML(raw), let root = CMSXMLTreeBuilder.parse(raw.data) {
            let vids = root.descendants("video")
            let items = vids.compactMap { parseXMLItem($0, cid: tid) }
            let total = root.descendants("list").first.flatMap { Int($0.attrs["total"] ?? "") } ?? items.count
            return (items, max(total, items.count))
        }
        throw AnimeError.message("该源返回的不是 CMS 接口数据")
    }

    static func search(api: String, key: String, page: Int) async throws -> [AnimeItem] {
        let raw = try await fetch(api, ["ac": "videolist", "wd": key, "pg": String(page)])
        if let obj = jsonDict(raw) {
            let list = obj["list"] as? [[String: Any]] ?? []
            return list.compactMap { parseItem($0, cid: "") }
        }
        if looksLikeXML(raw), let root = CMSXMLTreeBuilder.parse(raw.data) {
            return root.descendants("video").compactMap { parseXMLItem($0, cid: "") }
        }
        throw AnimeError.message("该源不支持搜索或返回格式异常")
    }

    // MARK: 详情

    private static func detailFromJSONRow(_ row: [String: Any], fallbackId: String) -> AnimeDetail {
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
        return AnimeDetail(id: str(row["vod_id"]).isEmpty ? fallbackId : str(row["vod_id"]),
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

    static func detail(api: String, id: String) async throws -> AnimeDetail {
        let raw = try await fetch(api, ["ac": "videolist", "ids": id])
        if let obj = jsonDict(raw) {
            var list = obj["list"] as? [[String: Any]] ?? []
            if list.isEmpty, let raw2 = try? await fetch(api, ["ac": "detail", "ids": id]), let obj2 = jsonDict(raw2) {
                list = obj2["list"] as? [[String: Any]] ?? []
            }
            guard let row = list.first else { throw AnimeError.message("未找到该影片详情") }
            return detailFromJSONRow(row, fallbackId: id)
        }
        if looksLikeXML(raw), let root = CMSXMLTreeBuilder.parse(raw.data) {
            guard let video = root.descendants("video").first else {
                throw AnimeError.message("未找到该影片详情")
            }
            var parts: [AnimePart] = []
            let dds = video.descendants("dd")
            for (index, dd) in dds.enumerated() {
                let flag = dd.attrs["flag"]?.isEmpty == false ? dd.attrs["flag"]! : "线路\(index + 1)"
                let body = dd.trimmedText
                let rawEps = body.components(separatedBy: "#").filter { !$0.isEmpty }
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
                parts.append(AnimePart(play: "g\(index)", playZh: flag, episodes: titles, directURLs: urls))
            }
            let content = video.value("des").isEmpty ? video.value("content") : video.value("des")
            return AnimeDetail(id: video.value("id").isEmpty ? id : video.value("id"),
                               name: video.value("name"),
                               pic: video.value("pic"),
                               year: video.value("year"),
                               area: video.value("area"),
                               remark: video.value("note"),
                               actor: video.value("actor"),
                               director: video.value("director"),
                               content: clean(content),
                               parts: parts)
        }
        throw AnimeError.message("该源返回的不是 CMS 接口数据")
    }
}

// MARK: - 当前源路由（内置 Comic City 源 / TVBox 订阅源）

enum ContentService {
    static var store: SubscriptionStore { SubscriptionStore.shared }

    static var activeSite: TVBoxSite? { store.activeSite }

    static var isBuiltin: Bool { activeSite?.isBuiltin ?? true }

    private static func isBaxlanActive() -> Bool {
        activeSite?.isBaxlan ?? false
    }

    /// drpy2 JS 规则源（api 是 .js 引擎、ext 是规则 js）
    static func isDrpySite(_ site: TVBoxSite?) -> Bool {
        guard let site, !site.isBuiltin else { return false }
        return site.kindLabel == "JS" && !site.ext.isEmpty && !site.ext.hasSuffix(".jar")
    }

    static func categories() async throws -> [AnimeChannel] {
        if isBaxlanActive() { return BuiltinBaxlan.categories() }
        if isDrpySite(activeSite), let site = activeSite {
            return try await DrpyEngine.shared.categories(site: site)
        }
        guard let site = activeSite, !site.isBuiltin else {
            return try await AnimeAPI.channels()
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源：可在「设置 → 订阅管理」查看配置，客户端暂不支持执行 \(site.kindLabel) 脚本")
        }
        return try await GenericCMS.categories(api: site.api)
    }

    static func videos(channel: String, page: Int, filters: AnimeFilters) async throws -> (items: [AnimeItem], total: Int) {
        if isBaxlanActive() {
            return try await BuiltinBaxlan.videos(channel: channel, page: page)
        }
        if isDrpySite(activeSite), let site = activeSite {
            return try await DrpyEngine.shared.videos(site: site, tid: channel, page: page)
        }
        guard let site = activeSite, !site.isBuiltin else {
            return try await AnimeAPI.videos(channel: channel, page: page, filters: filters)
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源，暂不支持直接播放")
        }
        return try await GenericCMS.videos(api: site.api, tid: channel, page: page)
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        if isBaxlanActive() {
            return try await BuiltinBaxlan.search(key: key, page: page)
        }
        if isDrpySite(activeSite), let site = activeSite {
            return try await DrpyEngine.shared.search(site: site, key: key, page: page)
        }
        guard let site = activeSite, !site.isBuiltin else {
            return try await AnimeAPI.search(key: key, page: page)
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源，暂不支持搜索")
        }
        return try await GenericCMS.search(api: site.api, key: key, page: page)
    }

    static func detail(id: String) async throws -> AnimeDetail {
        if isBaxlanActive() {
            return try await BuiltinBaxlan.detail(id: id)
        }
        if isDrpySite(activeSite), let site = activeSite {
            return try await DrpyEngine.shared.detail(site: site, id: id)
        }
        guard let site = activeSite, !site.isBuiltin else {
            return try await AnimeAPI.detail(id: id)
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源，暂不支持直接播放")
        }
        return try await GenericCMS.detail(api: site.api, id: id)
    }

    static func buildSources(detail: AnimeDetail) async -> [AnimeSource] {
        if let site = activeSite, isDrpySite(site), !detail.parts.isEmpty {
            return detail.parts.map { part in
                AnimeSource(id: part.play, name: part.playZh, play: part.play, quality: "",
                            episodes: part.episodes, directURLs: part.directURLs, drpyExt: site.ext)
            }
        }
        if detail.parts.contains(where: { !$0.directURLs.isEmpty }) {
            return detail.parts.map { part in
                AnimeSource(id: part.play, name: part.playZh, play: part.play, quality: "", episodes: part.episodes, directURLs: part.directURLs)
            }
        }
        return await AnimeAPI.buildSources(detail: detail)
    }
}
