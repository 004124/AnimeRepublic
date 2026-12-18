import Foundation

/// 第七个内置源：韩剧影视（由 韩剧影视.py 原生移植）
enum BuiltinHanju {
    static let homeURL = "https://www.hanju7.com"
    static let ua = "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/135.0.0.0 Mobile Safari/537.36"
    static let errorPlayURL = "https://kjjsaas-sh.oss-cn-shanghai.aliyuncs.com/u/3401405881/20240818-936952-fc31b16575e80a7562cdb1f81a39c6b0.mp4"
    static let placeholderPic = "https://youke2.picui.cn/s1/2025/12/21/694796745c0c6.png"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 18
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    private static func headers() -> [String: String] {
        ["User-Agent": ua, "Referer": homeURL + "/"]
    }

    private static func fetch(_ urlString: String) async -> String {
        guard let url = URL(string: AnimeURL.encode(urlString)) else { return "" }
        var request = URLRequest(url: url)
        request.timeoutInterval = 18
        headers().forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        if let (data, _) = try? await session.data(for: request) {
            return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        }
        return ""
    }

    private static func postForm(_ urlString: String, form: [String: String]) async -> String {
        guard let url = URL(string: AnimeURL.encode(urlString)) else { return "" }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 18
        headers().forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.map { k, v in
            let ev = v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? v
            return "\(k)=\(ev)"
        }.joined(separator: "&").data(using: .utf8)
        if let (data, _) = try? await session.data(for: request) {
            return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        }
        return ""
    }

    private static func clean(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities: [(String, String)] = [("&nbsp;", " "), ("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("\u{00a0}", " ")]
        for (a, b) in entities { text = text.replacingOccurrences(of: a, with: b) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func first(_ pattern: String, in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return "" }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 else { return "" }
        return ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func all(_ pattern: String, in text: String, group: Int = 1) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard m.numberOfRanges > group else { return nil }
            return ns.substring(with: m.range(at: group)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private static func attr(_ name: String, in tag: String) -> String {
        var v = first("\(name)\\s*=\\s*\"([^\"]*)\"", in: tag)
        if v.isEmpty { v = first("\(name)\\s*=\\s*'([^']*)'", in: tag) }
        return v
    }

    private static func absPic(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        if s.hasPrefix("http") { return s }
        if s.hasPrefix("//") { return "https:" + s }
        return s
    }

    private static func parseList(_ html: String) -> [AnimeItem] {
        let ul = first("<div class=\"list\">.*?<ul>(.*?)</ul>", in: html)
        guard !ul.isEmpty else { return [] }
        var out: [AnimeItem] = []
        for li in all("<li[^>]*>(.*?)</li>", in: ul) {
            let anchor = first("<a[^>]*>", in: li)
            let href = attr("href", in: anchor)
            guard !href.isEmpty else { continue }
            let pic = absPic(attr("data-original", in: anchor))
            let title = attr("title", in: anchor)
            let text = clean(first("<a[^>]*>(.*?)</a>", in: li))
            let name = title.isEmpty ? text : title
            guard !name.isEmpty else { continue }
            let remark = clean(first("<span class=\"tip\"[^>]*>(.*?)</span>", in: li))
            out.append(AnimeItem(id: href, name: name, pic: pic, remark: remark, year: "", area: "", cid: ""))
        }
        return out
    }

    private static func parseTextList(_ html: String) -> [AnimeItem] {
        let ul = first("<div class=\"txt\">.*?<ul>(.*?)</ul>", in: html)
        let scope = ul.isEmpty ? html : ul
        var out: [AnimeItem] = []
        for li in all("<li[^>]*>(.*?)</li>", in: scope) {
            let anchor = first("<a[^>]*>", in: li)
            let href = attr("href", in: anchor)
            guard !href.isEmpty else { continue }
            let name = clean(first("<a[^>]*>(.*?)</a>", in: li))
            guard !name.isEmpty else { continue }
            let remark = clean(first("id=\"actor\"[^>]*>(.*?)</", in: li))
            out.append(AnimeItem(id: href, name: name, pic: placeholderPic, remark: remark, year: "", area: "", cid: ""))
        }
        return out
    }

    static func categories() -> [AnimeChannel] {
        [
            AnimeChannel(id: "1", name: "韩剧", types: [], areas: [], years: []),
            AnimeChannel(id: "3", name: "韩国电影", types: [], areas: [], years: []),
            AnimeChannel(id: "4", name: "韩国综艺", types: [], areas: [], years: []),
            AnimeChannel(id: "hot", name: "排行榜", types: [], areas: [], years: []),
            AnimeChannel(id: "new", name: "最新更新", types: [], areas: [], years: [])
        ]
    }

    static func videos(channel: String, page: Int, filters: AnimeFilters) async throws -> (items: [AnimeItem], total: Int) {
        let cid = channel.isEmpty ? "1" : channel
        let pg = max(1, page)
        let html: String
        if cid == "hot" || cid == "new" {
            html = await fetch("\(homeURL)/\(cid).html")
            let items = parseTextList(html)
            return (items, items.count)
        }
        let year = filters.year
        let sort = (filters.type == "newstime" || filters.type == "onclick") ? filters.type : ""
        let pageSuffix = pg <= 1 ? "" : "\(pg)"
        html = await fetch("\(homeURL)/list/\(cid)-\(year)-\(sort)-\(pageSuffix).html")
        let items = parseList(html)
        return (items, items.isEmpty ? 0 : max(9999, pg * 30))
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        let kw = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return [] }
        let html = await postForm(homeURL + "/search/", form: ["show": "searchkey", "keyboard": kw])
        return parseTextList(html)
    }

    private static func decryptPlay(_ pid: String) async -> String {
        let encoded = pid.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? pid
        let text = await fetch(homeURL + "/u/u1.php?ud=\(encoded)")
        guard !text.isEmpty else { return errorPlayURL }
        var key = Data("my-to-newhan-2025".utf8)
        if key.count < 32 { key.append(Data(count: 32 - key.count)) }
        if let plain = AnimeCrypto.aesDecryptCBCBase64IVPrefix(text, key: key) {
            let trimmed = plain.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return errorPlayURL
    }

    static func detail(id: String) async throws -> AnimeDetail {
        let url = id.hasPrefix("http") ? id : homeURL + (id.hasPrefix("/") ? id : "/" + id)
        let html = await fetch(url)
        guard !html.isEmpty else { throw AnimeError.message("韩小圈详情获取失败") }
        let infoBlock = first("<div class=\"info\"[^>]*>(.*?)</div>", in: html)
        let scopeInfo = infoBlock.isEmpty ? html : infoBlock
        var name = ""
        var actor = ""
        var typeName = ""
        var remark = ""
        var year = ""
        for dl in all("<dl[^>]*>(.*?)</dl>", in: scopeInfo) {
            let dt = clean(first("<dt[^>]*>(.*?)</dt>", in: dl))
            let dd = clean(first("<dd[^>]*>(.*?)</dd>", in: dl))
            if dt.contains("片名") { name = dd }
            else if dt.contains("主演") { actor = dd }
            else if dt.contains("电视") { typeName = dd }
            else if dt.contains("状态") || dt.contains("集数") { if remark.isEmpty { remark = dd } }
            else if dt.contains("上映") { year = dd }
        }
        if name.isEmpty {
            name = clean(first("<div class=\"name\">\\s*<dl>\\s*<dd[^>]*>(.*?)</dd>", in: html))
        }
        var pic = first("data-original=\"([^\"]+)\"", in: html)
        if pic.isEmpty { pic = placeholderPic }
        var content = clean(first("<div class=\"juqing\"[^>]*>\\s*<p>(.*?)</p>", in: html))
        if content.isEmpty { content = clean(first("class=\"juqing\"[^>]*>(.*?)</div>", in: html)) }

        let playBlock = first("<div class=\"play\"[^>]*>(.*?)</div>", in: html)
        let scope = playBlock.isEmpty ? html : playBlock
        var names: [String] = []
        var pids: [String] = []
        for li in all("<li[^>]*>(.*?)</li>", in: scope) {
            let anchor = first("<a[^>]*>", in: li)
            let onclick = attr("onclick", in: anchor)
            var pid = first("'(.*?)'", in: onclick)
            if pid.isEmpty { pid = first("\\\"(.*?)\\\"", in: onclick) }
            let epName = clean(first("<a[^>]*>(.*?)</a>", in: li))
            if epName.isEmpty || pid.isEmpty { continue }
            names.append(epName)
            pids.append(pid)
        }
        var urls = [String](repeating: errorPlayURL, count: pids.count)
        if !pids.isEmpty {
            let resolved = await withTaskGroup(of: (Int, String).self) { group -> [(Int, String)] in
                for (i, pid) in pids.enumerated() {
                    group.addTask { (i, await decryptPlay(pid)) }
                }
                var out: [(Int, String)] = []
                for await item in group { out.append(item) }
                return out
            }
            for (i, u) in resolved where urls.indices.contains(i) { urls[i] = u }
        }
        let parts: [AnimePart] = names.isEmpty ? [] : [
            AnimePart(play: "hanju", playZh: "恒轩", episodes: names, directURLs: urls)
        ]
        return AnimeDetail(id: id, name: name, pic: absPic(pic), year: year, area: typeName,
                           remark: remark, actor: actor, director: "", content: content, parts: parts)
    }
}
