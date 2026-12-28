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

    /// 统一拼接 CMS 接口地址：兼容末尾带 `/`、`?`/`&`、已有查询参数和 `apikey` 的第三方源，
    /// 并覆盖旧的 ac/wd/ids/pg/t 参数，避免出现重复参数或 `??ac=` 导致搜索失效。
    private static func buildURL(_ api: String, _ params: [String: String]) -> String {
        let raw = api.trimmingCharacters(in: .whitespacesAndNewlines)
        var base = raw
        var extras: [(String, String)] = []
        if let qIndex = raw.firstIndex(of: "?") {
            base = String(raw[..<qIndex])
            let query = String(raw[raw.index(after: qIndex)...])
            for pair in query.split(separator: "&", omittingEmptySubsequences: true) {
                let text = String(pair)
                let parts = text.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let key = parts.first.map(String.init) ?? ""
                let value = parts.count > 1 ? String(parts[1]) : ""
                let reserved = ["ac", "wd", "ids", "pg", "t"].contains(key) || params[key] != nil
                if !reserved { extras.append((key, value)) }
            }
        }
        base = base.trimmingCharacters(in: CharacterSet(charactersIn: "?&"))
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.~")
        var queryParts: [String] = extras.map { pair in
            "\(pair.0)=\(pair.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? pair.1)"
        }
        for (key, value) in params where !value.isEmpty {
            queryParts.append("\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)")
        }
        return base + (queryParts.isEmpty ? "" : "?" + queryParts.joined(separator: "&"))
    }

    private static func fetch(_ api: String, _ params: [String: String]) async throws -> Raw {
        let urlString = buildURL(api, params)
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
        let id = str(row["vod_id"]).isEmpty ? str(row["id"]) : str(row["vod_id"])
        guard !id.isEmpty else { return nil }
        let name = str(row["vod_name"]).isEmpty ? str(row["name"]) : str(row["vod_name"])
        let pic = str(row["vod_pic"]).isEmpty ? str(row["pic"]) : str(row["vod_pic"])
        let remark = str(row["vod_remarks"]).isEmpty ? str(row["remark"]) : str(row["vod_remarks"])
        return AnimeItem(id: id,
                         name: name,
                         pic: pic,
                         remark: remark,
                         year: str(row["vod_year"]).isEmpty ? str(row["year"]) : str(row["vod_year"]),
                         area: str(row["vod_area"]).isEmpty ? str(row["area"]) : str(row["vod_area"]),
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
        var lastError: Error = AnimeError.message("该源不支持搜索或返回格式异常")
        var parsedEmpty = false
        // 不同 TVBox CMS 源对 ac 参数支持不一致：部分只认 detail，部分只认 videolist
        for ac in ["videolist", "detail"] {
            do {
                let raw = try await fetch(api, ["ac": ac, "wd": key, "pg": String(page)])
                if let obj = jsonDict(raw) {
                    let list = obj["list"] as? [[String: Any]] ?? []
                    let items = list.compactMap { parseItem($0, cid: "") }
                    if !items.isEmpty { return items }
                    parsedEmpty = true
                    continue
                }
                if looksLikeXML(raw), let root = CMSXMLTreeBuilder.parse(raw.data) {
                    let items = root.descendants("video").compactMap { parseXMLItem($0, cid: "") }
                    if !items.isEmpty { return items }
                    parsedEmpty = true
                    continue
                }
                lastError = AnimeError.message("该源不支持搜索或返回格式异常")
            } catch {
                lastError = error
            }
        }
        if parsedEmpty { return [] }
        throw lastError
    }

    // MARK: 详情

    private static func detailFromJSONRow(_ row: [String: Any], fallbackId: String) -> AnimeDetail {
        let playFrom = str(row["vod_play_from"]).isEmpty ? str(row["play_from"]) : str(row["vod_play_from"])
        let playURL = str(row["vod_play_url"]).isEmpty ? str(row["play_url"]) : str(row["vod_play_url"])
        let fromNames = playFrom.components(separatedBy: "$$$")
        let groups = playURL.components(separatedBy: "$$$")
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
        let contentRaw = str(row["vod_content"]).isEmpty ? (str(row["content"]).isEmpty ? str(row["des"]) : str(row["content"])) : str(row["vod_content"])
        return AnimeDetail(id: str(row["vod_id"]).isEmpty ? (str(row["id"]).isEmpty ? fallbackId : str(row["id"])) : str(row["vod_id"]),
                           name: str(row["vod_name"]).isEmpty ? str(row["name"]) : str(row["vod_name"]),
                           pic: str(row["vod_pic"]).isEmpty ? str(row["pic"]) : str(row["vod_pic"]),
                           year: str(row["vod_year"]).isEmpty ? str(row["year"]) : str(row["vod_year"]),
                           area: str(row["vod_area"]).isEmpty ? str(row["area"]) : str(row["vod_area"]),
                           remark: str(row["vod_remarks"]).isEmpty ? str(row["remark"]) : str(row["vod_remarks"]),
                           actor: str(row["vod_actor"]).isEmpty ? str(row["actor"]) : str(row["vod_actor"]),
                           director: str(row["vod_director"]).isEmpty ? str(row["director"]) : str(row["vod_director"]),
                           content: clean(contentRaw),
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

struct GlobalSearchGroup: Identifiable {
    let id: String
    let subID: String
    let siteKey: String
    let siteName: String
    let kind: String
    var items: [AnimeItem]
    var error: String?
}

struct GlobalSearchResult {
    let groups: [GlobalSearchGroup]
    let skipped: Int
    let failed: Int

    var totalItems: Int { groups.reduce(0) { $0 + $1.items.count } }
}

enum ContentService {
    static var store: SubscriptionStore { SubscriptionStore.shared }

    static var activeSite: TVBoxSite? { store.activeSite }

    static var isBuiltin: Bool { activeSite?.isBuiltin ?? true }

    private static func target(_ site: TVBoxSite?) -> TVBoxSite? { site ?? activeSite }

    /// drpy2 JS 规则源（api 是 .js 引擎、ext 是规则 js）
    static func isDrpySite(_ site: TVBoxSite?) -> Bool {
        guard let site else { return false }
        if site.isKugou {
            // 内置酷狗直接执行打包的 JS 规则；后台若下发 drpy 覆盖则走普通 drpy 路径
            return !site.ext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !site.ext.hasSuffix(".jar")
        }
        if site.isSinzar {
            // 内置 Sinzar 默认走原生 Swift 实现（单次请求约 0.2~1 秒，搜索稳定返回）；
            // 仅当后台把 api 覆盖成非 builtin:// 的自定义规则且 ext 非空时才走 drpy JS 规则
            let api = site.api.trimmingCharacters(in: .whitespacesAndNewlines)
            let ext = site.ext.trimmingCharacters(in: .whitespacesAndNewlines)
            return !api.hasPrefix("builtin://") && !api.isEmpty && !ext.isEmpty && !ext.hasSuffix(".jar")
        }
        guard !site.isBuiltin else { return false }
        return (site.kindLabel == "JS" || site.type == 2) && !site.ext.isEmpty && !site.ext.hasSuffix(".jar")
    }

    static func canSearch(_ site: TVBoxSite) -> Bool {
        if site.isBuiltin { return true }
        if isDrpySite(site) { return true }
        return site.isGenericPlayable
    }

    static func categories() async throws -> [AnimeChannel] {
        try await categories(site: nil)
    }

    static func categories(site: TVBoxSite?) async throws -> [AnimeChannel] {
        let site = target(site)
        if site?.isBasbas == true { return BuiltinBasbas.categories() }
        if site?.isWangwang == true { return BuiltinWangwang.categories() }
        if site?.isKoznak == true { return BuiltinKoznak.categories() }
        if site?.isSinzar == true, !isDrpySite(site) { return try await BuiltinSinzar.categories() }
        if site?.isHanxiaoquan == true { return BuiltinHanxiaoquan.categoriesList() }
        if site?.isZoklan == true { return BuiltinZoklan.categories() }
        if site?.isBaxlan == true { return BuiltinBaxlan.categories() }
        if isDrpySite(site), let site {
            return try await DrpyEngine.shared.categories(site: site)
        }
        guard let site, !site.isBuiltin else {
            return try await AnimeAPI.channels()
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源：可在「设置 → 订阅管理」查看配置，客户端暂不支持执行 \(site.kindLabel) 脚本")
        }
        return try await GenericCMS.categories(api: site.api)
    }

    static func videos(channel: String, page: Int, filters: AnimeFilters) async throws -> (items: [AnimeItem], total: Int) {
        try await videos(channel: channel, page: page, filters: filters, site: nil)
    }

    static func videos(channel: String, page: Int, filters: AnimeFilters, site: TVBoxSite?) async throws -> (items: [AnimeItem], total: Int) {
        let site = target(site)
        if site?.isBasbas == true {
            return try await BuiltinBasbas.videos(channel: channel, page: page, filters: filters)
        }
        if site?.isWangwang == true {
            return try await BuiltinWangwang.videos(channel: channel, page: page, filters: filters)
        }
        if site?.isKoznak == true {
            return try await BuiltinKoznak.videos(channel: channel, page: page, filters: filters)
        }
        if site?.isSinzar == true, !isDrpySite(site) {
            return try await BuiltinSinzar.videos(channel: channel, page: page, filters: filters)
        }
        if site?.isHanxiaoquan == true {
            return try await BuiltinHanxiaoquan.videos(channel: channel, page: page)
        }
        if site?.isZoklan == true {
            return try await BuiltinZoklan.videos(channel: channel, page: page)
        }
        if site?.isBaxlan == true {
            return try await BuiltinBaxlan.videos(channel: channel, page: page)
        }
        if isDrpySite(site), let site {
            return try await DrpyEngine.shared.videos(site: site, tid: channel, page: page, filters: filters)
        }
        guard let site, !site.isBuiltin else {
            return try await AnimeAPI.videos(channel: channel, page: page, filters: filters)
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源，暂不支持直接播放")
        }
        return try await GenericCMS.videos(api: site.api, tid: channel, page: page)
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        try await search(key: key, page: page, site: nil)
    }

    static func search(key: String, page: Int, site: TVBoxSite?) async throws -> [AnimeItem] {
        let site = target(site)
        if site?.isBasbas == true {
            return try await BuiltinBasbas.search(key: key, page: page)
        }
        if site?.isWangwang == true {
            return try await BuiltinWangwang.search(key: key, page: page)
        }
        if site?.isKoznak == true {
            return try await BuiltinKoznak.search(key: key, page: page)
        }
        if site?.isSinzar == true, !isDrpySite(site) {
            return try await BuiltinSinzar.search(key: key, page: page)
        }
        if site?.isHanxiaoquan == true {
            return try await BuiltinHanxiaoquan.search(key: key, page: page)
        }
        if site?.isZoklan == true {
            return try await BuiltinZoklan.search(key: key, page: page)
        }
        if site?.isBaxlan == true {
            return try await BuiltinBaxlan.search(key: key, page: page)
        }
        if isDrpySite(site), let site {
            return try await DrpyEngine.shared.search(site: site, key: key, page: page)
        }
        guard let site, !site.isBuiltin else {
            return try await AnimeAPI.search(key: key, page: page)
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源，暂不支持搜索")
        }
        return try await GenericCMS.search(api: site.api, key: key, page: page)
    }

    static func detail(id: String) async throws -> AnimeDetail {
        try await detail(id: id, site: nil)
    }

    static func detail(id: String, site: TVBoxSite?) async throws -> AnimeDetail {
        let site = target(site)
        if site?.isBasbas == true {
            return try await BuiltinBasbas.detail(id: id)
        }
        if site?.isWangwang == true {
            return try await BuiltinWangwang.detail(id: id)
        }
        if site?.isKoznak == true {
            return try await BuiltinKoznak.detail(id: id)
        }
        if site?.isSinzar == true, !isDrpySite(site) {
            return try await BuiltinSinzar.detail(id: id)
        }
        if site?.isHanxiaoquan == true {
            return try await BuiltinHanxiaoquan.detail(id: id)
        }
        if site?.isZoklan == true {
            return try await BuiltinZoklan.detail(id: id)
        }
        if site?.isBaxlan == true {
            return try await BuiltinBaxlan.detail(id: id)
        }
        if isDrpySite(site), let site {
            return try await DrpyEngine.shared.detail(site: site, id: id)
        }
        guard let site, !site.isBuiltin else {
            return try await AnimeAPI.detail(id: id)
        }
        guard site.isGenericPlayable else {
            throw AnimeError.message("该源为 \(site.kindLabel) 解析源，暂不支持直接播放")
        }
        return try await GenericCMS.detail(api: site.api, id: id)
    }

    static func buildSources(detail: AnimeDetail) async -> [AnimeSource] {
        await buildSources(detail: detail, site: nil)
    }

    static func buildSources(detail: AnimeDetail, site: TVBoxSite?) async -> [AnimeSource] {
        let site = target(site)
        if let site, isDrpySite(site), !detail.parts.isEmpty {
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

    // MARK: - 聚合搜索（所有已添加源并发搜索）

    private static func unavailableReason(_ site: TVBoxSite) -> String? {
        if site.isBuiltin { return nil }
        if isDrpySite(site) { return nil }
        if site.isGenericPlayable { return nil }
        return "该源类型为 \(site.kindLabel)，当前无法执行搜索"
    }

    private static func runWithTimeout<T>(seconds: Double, operation: @escaping () async throws -> T) async -> Result<T, Error> {
        await withTaskGroup(of: Result<T, Error>?.self) { group -> Result<T, Error> in
            group.addTask {
                do { return .success(try await operation()) }
                catch { return .failure(error) }
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            if let first = await group.next(), let result = first {
                group.cancelAll()
                return result
            }
            group.cancelAll()
            return .failure(AnimeError.message("搜索超时"))
        }
    }

    static func aggregateSearch(key: String, page: Int = 1,
                                onPartial: (@MainActor (GlobalSearchResult) -> Void)? = nil) async -> GlobalSearchResult {
        let all = store.allSites()
        var supported: [(sub: TVBoxSubscription, site: TVBoxSite)] = []
        var skipped = 0
        for item in all {
            if canSearch(item.site) {
                supported.append(item)
            } else {
                skipped += 1
            }
        }
        var groups: [GlobalSearchGroup] = []
        var failed = 0
        await withTaskGroup(of: (Int, Result<[AnimeItem], Error>).self) { group in
            for (index, item) in supported.enumerated() {
                let site = item.site
                group.addTask {
                    // 并发搜索全部源：单源 30 秒超时（drpy 规则首次初始化需要加载 JS 运行时）
                    let result = await runWithTimeout(seconds: 30) {
                        try await ContentService.search(key: key, page: page, site: site)
                    }
                    return (index, result)
                }
            }
            // 每个源完成就立即回调部分结果，不再等待所有源（包括慢源）全部结束
            for await (index, result) in group {
                let item = supported[index]
                let groupID = "\(item.sub.id)|\(item.site.key)"
                switch result {
                case .success(let items):
                    let annotated = items.map { original -> AnimeItem in
                        var x = original
                        x.siteSubID = item.sub.id
                        x.siteKey = item.site.key
                        x.siteName = item.site.name
                        return x
                    }
                    if !annotated.isEmpty {
                        groups.append(GlobalSearchGroup(id: groupID, subID: item.sub.id, siteKey: item.site.key,
                                                        siteName: item.site.name, kind: item.site.kindLabel,
                                                        items: annotated, error: nil))
                    }
                case .failure(let error):
                    failed += 1
                    let message = error.localizedDescription
                    if !message.contains("超时") && !message.contains("暂不支持") {
                        // 单源失败不阻塞其它源；仅在没有任何结果时用于界面提示
                        groups.append(GlobalSearchGroup(id: groupID, subID: item.sub.id, siteKey: item.site.key,
                                                        siteName: item.site.name, kind: item.site.kindLabel,
                                                        items: [], error: message))
                    }
                }
                if let onPartial {
                    let sorted = Self.sortSearchGroups(groups)
                    let snapshot = GlobalSearchResult(groups: sorted, skipped: skipped, failed: failed)
                    await MainActor.run { onPartial(snapshot) }
                }
            }
        }
        // 有结果的源排前面，空/失败组仅用于诊断展示
        let sortedGroups = Self.sortSearchGroups(groups)
        return GlobalSearchResult(groups: sortedGroups, skipped: skipped, failed: failed)
    }

    private static func sortSearchGroups(_ groups: [GlobalSearchGroup]) -> [GlobalSearchGroup] {
        groups.sorted { a, b in
            if a.items.isEmpty != b.items.isEmpty { return !a.items.isEmpty }
            return a.siteName < b.siteName
        }
    }
}
