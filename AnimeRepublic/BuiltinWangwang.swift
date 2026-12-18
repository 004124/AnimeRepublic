import Foundation

/// 第六个内置源：旺旺(农民)影视（由 旺旺(农民)影视.py 原生移植）
enum BuiltinWangwang {
    static let host = "https://vip.wwgz.cn:5200"
    static let ua = "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 18
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    private static func headers() -> [String: String] {
        ["User-Agent": ua, "Referer": host + "/"]
    }

    private static func fetch(_ urlString: String) async -> String {
        let abs = absolute(urlString)
        guard let url = URL(string: AnimeURL.encode(abs)) else { return "" }
        for _ in 0..<2 {
            var request = URLRequest(url: url)
            request.timeoutInterval = 18
            headers().forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
            if let (data, _) = try? await session.data(for: request) {
                let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                if text.count >= 200 || text.contains("vod-detail") || text.contains("mac_url") { return text }
                if !text.isEmpty { return text }
            }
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

    private static func absolute(_ link: String) -> String {
        let s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("http") { return s }
        if s.hasPrefix("//") { return "https:" + s }
        if let base = URL(string: host + "/"), let u = URL(string: s, relativeTo: base) { return u.absoluteString }
        return host + "/" + s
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

    private static func parseList(_ page: String) -> [AnimeItem] {
        guard let regex = try? NSRegularExpression(pattern: "<li>\\s*<a href=\"([^\"]*vod-detail[^\"]*)\"[^>]*>(.*?)</a>\\s*</li>", options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        let ns = page as NSString
        var out: [AnimeItem] = []
        var seen = Set<String>()
        for m in regex.matches(in: page, options: [], range: NSRange(location: 0, length: ns.length)) {
            guard m.numberOfRanges > 2 else { continue }
            let link = ns.substring(with: m.range(at: 1))
            let inner = ns.substring(with: m.range(at: 2))
            guard seen.insert(link).inserted else { continue }
            let title = clean(first("class=\"sTit\"[^>]*>(.*?)</span>", in: inner))
            guard !title.isEmpty else { continue }
            var pic = first("data-echo=\"([^\"]+)\"", in: inner)
            if pic.isEmpty { pic = first("data-src=\"([^\"]+)\"", in: inner) }
            if pic.isEmpty { pic = first("<img[^>]+src=\"([^\"]+)\"", in: inner) }
            if pic.hasPrefix("//") { pic = "https:" + pic }
            pic = pic.replacingOccurrences(of: "https://pic.lzzypic.com", with: "https://img.lzzyimg.com")
            var remarks = clean(first("class=\"sBottom\"[^>]*>(.*?)</span>\\s*</div>", in: inner))
            if remarks.isEmpty { remarks = clean(first("class=\"sBottom\"[^>]*>(.*?)</span>", in: inner)) }
            remarks = remarks.replacingOccurrences(of: "\\d+\\.\\d+$", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
            out.append(AnimeItem(id: absolute(link), name: title, pic: pic, remark: remarks, year: "", area: "", cid: ""))
        }
        return out
    }

    static func categories() -> [AnimeChannel] {
        [
            AnimeChannel(id: "12", name: "国产剧", types: [], areas: [], years: []),
            AnimeChannel(id: "1", name: "电影", types: [], areas: [], years: []),
            AnimeChannel(id: "2", name: "电视剧", types: [], areas: [], years: []),
            AnimeChannel(id: "3", name: "综艺", types: [], areas: [], years: []),
            AnimeChannel(id: "4", name: "动漫", types: [], areas: [], years: []),
            AnimeChannel(id: "26", name: "短剧", types: [], areas: [], years: [])
        ]
    }

    static func videos(channel: String, page: Int, filters: AnimeFilters) async throws -> (items: [AnimeItem], total: Int) {
        let pg = max(1, page)
        let url: String
        if channel.isEmpty {
            url = host + "/"
        } else {
            url = "\(host)/vod-list-id-\(channel)-pg-\(pg).html"
        }
        let html = await fetch(url)
        let items = parseList(html)
        return (items, items.isEmpty ? 0 : max(9999, pg * 30))
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        let kw = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return [] }
        let html = await postForm(host + "/index.php?m=vod-search", form: ["wd": kw])
        return parseList(html)
    }

    /// 从播放页内嵌 mac_url 解析指定线路的直链；失败时回退播放页 URL
    private static func resolveLine(pageURLs: [String], lineIndex: Int) async -> [String] {
        guard let firstPage = pageURLs.first else { return [] }
        let html = await fetch(firstPage)
        var mac = first("mac_url\\s*=\\s*['\"](.*?)['\"]\\s*;", in: html)
        guard !mac.isEmpty else { return pageURLs }
        mac = mac.replacingOccurrences(of: "\\/", with: "/")
        let lines = mac.components(separatedBy: "$$$")
        let line = (lineIndex >= 0 && lineIndex < lines.count) ? lines[lineIndex] : (lines.first ?? "")
        let entries = line.components(separatedBy: "#").filter { !$0.isEmpty }
        var urls: [String] = []
        for entry in entries {
            let comps = entry.components(separatedBy: "$")
            if comps.count >= 2 { urls.append(comps[1]) }
        }
        guard urls.count >= pageURLs.count || !urls.isEmpty else { return pageURLs }
        if urls.count == pageURLs.count { return urls }
        // 数量略有出入时按索引对齐，缺失部分回退播放页
        var out: [String] = []
        for i in 0..<pageURLs.count { out.append(i < urls.count ? urls[i] : pageURLs[i]) }
        return out
    }

    static func detail(id: String) async throws -> AnimeDetail {
        let page = await fetch(id)
        guard !page.isEmpty else { throw AnimeError.message("旺旺影视详情获取失败") }
        var title = first("<title>《([^》]+)》", in: page)
        if title.isEmpty { title = first("<img[^>]+alt=\"([^\"]+)\"", in: page) }
        var pic = first("<img[^>]+src=\"([^\"]+)\"", in: page)
        if pic.hasPrefix("//") { pic = "https:" + pic }
        let year = clean(first("年代：\\s*<em>(.*?)</em>", in: page))
        var content = clean(first("class=\"detail-con\".*?<p>(.*?)</p>", in: page))
        content = content.replacingOccurrences(of: "^简\\s*介：", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        var actor = clean(first("class=\"sDes\"[^>]*>(.*?)</", in: page))
        actor = actor.replacingOccurrences(of: "主演：", with: "").trimmingCharacters(in: .whitespacesAndNewlines)

        let tabBox = first("id=\"leftTabBox\"[^>]*>(.*)", in: page)
        let scope = tabBox.isEmpty ? page : tabBox
        var lineNames: [String] = []
        let hdBlocks = all("<div class=\"hd\"><ul>(.*?)</ul>", in: scope)
        for block in hdBlocks {
            lineNames.append(contentsOf: all("<li>(.*?)</li>", in: block).map(clean))
        }
        let numBlocks = all("class=\"numList\"[^>]*>(.*?)</ul>", in: scope)
        var groups: [[(String, String)]] = []
        for block in numBlocks {
            guard let regex = try? NSRegularExpression(pattern: "<a href=\"([^\"]*vod-play[^\"]*)\"[^>]*>(.*?)</a>", options: [.dotMatchesLineSeparators, .caseInsensitive]) else { continue }
            let ns = block as NSString
            var eps: [(String, String)] = []
            for m in regex.matches(in: block, options: [], range: NSRange(location: 0, length: ns.length)) {
                guard m.numberOfRanges > 2 else { continue }
                let href = absolute(ns.substring(with: m.range(at: 1)))
                let name = clean(ns.substring(with: m.range(at: 2)))
                if !name.isEmpty { eps.append((name, href)) }
            }
            eps.reverse() // 站点选集倒序
            if !eps.isEmpty { groups.append(eps) }
        }
        if lineNames.count < groups.count {
            for i in lineNames.count..<groups.count { lineNames.append("线路\(i + 1)") }
        }
        var parts: [AnimePart] = []
        for (i, group) in groups.enumerated() {
            let names = group.map { $0.0 }
            let pages = group.map { $0.1 }
            let direct = await resolveLine(pageURLs: pages, lineIndex: i)
            let line = i < lineNames.count && !lineNames[i].isEmpty ? lineNames[i] : "线路\(i + 1)"
            parts.append(AnimePart(play: "g\(i)", playZh: line, episodes: names, directURLs: direct))
        }
        return AnimeDetail(id: id, name: title, pic: pic, year: year, area: "", remark: "",
                           actor: actor, director: "", content: content, parts: parts)
    }
}
