import Foundation

/// 第三个内置源：Zoklan 影视（把 zoklan.php 的接口逻辑原生化到 Swift）
enum BuiltinZoklan {
    private static let base = "https://www.zoqlan.com/ruifenglb_api.php"
    private static let signKey = "dd22293e92b310426de63073d2940dac"
    private static let limit = 15

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 24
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

    private static func clean(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        text = text.replacingOccurrences(of: "&quot;", with: "\"")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fetch(_ path: String) async throws -> [String: Any] {
        let encoded = AnimeURL.encode(base + path)
        guard let url = URL(string: encoded) else { throw AnimeError.message("Zoklan 接口地址无效") }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(signKey, forHTTPHeaderField: "sign")
        request.setValue("app", forHTTPHeaderField: "type")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue(AnimeAPI.tvboxUA, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                throw AnimeError.message("Zoklan 返回 HTTP \(http.statusCode)")
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw AnimeError.message("Zoklan 返回数据格式异常")
            }
            return obj
        } catch let e as AnimeError {
            throw e
        } catch {
            throw AnimeError.message("Zoklan 请求失败：\(error.localizedDescription)")
        }
    }

    private static func parseList(_ root: [String: Any]) -> (items: [AnimeItem], total: Int) {
        let data = root["data"] as? [String: Any] ?? [:]
        let rows = data["list"] as? [[String: Any]] ?? root["list"] as? [[String: Any]] ?? []
        let items: [AnimeItem] = rows.compactMap { row in
            let id = str(row["vod_id"])
            guard !id.isEmpty else { return nil }
            return AnimeItem(id: id,
                             name: str(row["vod_name"]),
                             pic: str(row["vod_pic"]),
                             remark: str(row["vod_remarks"]).isEmpty ? str(row["vod_sub"]) : str(row["vod_remarks"]),
                             year: str(row["vod_year"]),
                             area: str(row["vod_area"]),
                             cid: "",
                             score: scoreText(row["vod_score"] ?? row["score"]))
        }
        let explicit = max(int(data["total"]), int(root["total"]))
        let total = max(explicit, items.count)
        return (items, total)
    }

    static func categories() -> [AnimeChannel] {
        [
            AnimeChannel(id: "1", name: "电影", types: [], areas: [], years: []),
            AnimeChannel(id: "2", name: "剧集", types: [], areas: [], years: []),
            AnimeChannel(id: "3", name: "短剧", types: [], areas: [], years: []),
            AnimeChannel(id: "4", name: "综艺", types: [], areas: [], years: [])
        ]
    }

    static func videos(channel: String, page: Int) async throws -> (items: [AnimeItem], total: Int) {
        var type = Int(channel) ?? 1
        if type < 1 || type > 4 { type = 1 }
        let pg = max(1, page)
        let root = try await fetch("/v1.vod?type=\(type)&limit=\(limit)&page=\(pg)")
        var result = parseList(root)
        if result.total <= result.items.count && result.items.count >= limit {
            result.total = pg * limit + limit
        }
        return result
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        let wd = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wd.isEmpty else { return [] }
        let pg = max(1, page)
        let encoded = wd.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? wd
        let root = try await fetch("/v1.vod?wd=\(encoded)&limit=\(limit)&page=\(pg)")
        return parseList(root).items
    }

    private static func parseEpisodes(_ decrypted: String) -> [(name: String, url: String)] {
        var out: [(String, String)] = []
        for piece in decrypted.components(separatedBy: "#") where !piece.isEmpty {
            if let range = piece.range(of: "$") {
                let name = String(piece[..<range.lowerBound])
                let url = String(piece[range.upperBound...])
                if !url.isEmpty { out.append((name, url)) }
            } else if piece.lowercased().hasPrefix("http") {
                out.append(("", piece))
            }
        }
        return out
    }

    static func detail(id: String) async throws -> AnimeDetail {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id
        let root = try await fetch("/v1.vod/detail?vod_id=\(encodedId)")
        guard let data = root["data"] as? [String: Any], !data.isEmpty else {
            throw AnimeError.message("Zoklan 详情获取失败")
        }
        let encPlay = str(data["vod_play_url"])
        var dec = AnimeCrypto.aesDecryptECBBase64(encPlay, key: signKey) ?? ""
        if dec.isEmpty && (encPlay.contains("$") || encPlay.lowercased().contains("http")) {
            dec = encPlay
        }
        let eps = parseEpisodes(dec)
        let multi = eps.count > 1
        var titles: [String] = []
        var urls: [String] = []
        for (i, ep) in eps.enumerated() {
            titles.append(multi ? (ep.name.isEmpty ? "第\(i + 1)集" : ep.name) : "HD")
            urls.append(ep.url)
        }
        let parts: [AnimePart]
        if titles.isEmpty {
            parts = []
        } else {
            parts = [AnimePart(play: "zoklan", playZh: "默认线路", episodes: titles,
                               directURLs: urls)]
        }
        return AnimeDetail(id: str(data["vod_id"]).isEmpty ? id : str(data["vod_id"]),
                           name: str(data["vod_name"]),
                           pic: str(data["vod_pic"]),
                           year: str(data["vod_year"]),
                           area: str(data["vod_area"]),
                           remark: str(data["vod_class"]),
                           actor: str(data["vod_actor"]),
                           director: str(data["vod_director"]),
                           content: clean(str(data["vod_content"])),
                           parts: parts,
                           score: scoreText(data["vod_score"] ?? data["score"]))
    }
}
