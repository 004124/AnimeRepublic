import Foundation
import Security

/// 第八个内置源：Koznak（由 koznakw.php 原生移植，带 VIP 会员凭据）
enum BuiltinKoznak {
    static let n39 = "http://epg.koznak.tv:36220/nn_cms/nn_cms_view/xjcbc/n39_a.php"
    static let n51 = "http://aaa.koznak.tv:88/nn_cms/nn_cms_view/xjcbc/n51_a.php"
    static let fallbackUID = "oc_51101440185183655281711547273"
    static let fallbackToken = "6618475488fb88f9d588dc0b4cf3bccf"
    static let fallbackDevice = "d50ec3136669935f"
    static let userInfoURL = "https://bilbil.ujma.cn/kozkoz/api.php?action=user-info"
    static let ua = "okhttp/4.9.3"

    private struct Creds {
        let uid: String
        let token: String
        let device: String
    }

    private static let credLock = NSLock()
    private static var cachedUID = fallbackUID
    private static var cachedToken = fallbackToken
    private static var cachedDevice = fallbackDevice
    private static var cachedExpireAt: Double = 0

    /// 自动从 user-info 接口获取当前有效会员 token；到期或 N51 报 TOKEN不存在 时刷新
    private static func credentials(force: Bool = false) async -> Creds {
        let now = Date().timeIntervalSince1970
        credLock.lock()
        if !force && !cachedToken.isEmpty && cachedExpireAt > now + 60 {
            let c = Creds(uid: cachedUID, token: cachedToken, device: cachedDevice)
            credLock.unlock()
            return c
        }
        credLock.unlock()

        if let u = URL(string: userInfoURL) {
            var req = URLRequest(url: u)
            req.timeoutInterval = 15
            req.setValue(ua, forHTTPHeaderField: "User-Agent")
            if let (data, _) = try? await session.data(for: req),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let d = obj["data"] as? [String: Any],
               let cur = d["current"] as? [String: Any] {
                let t = str(cur["web_token"])
                let uid = str(cur["user_id"])
                let dev = str(cur["device_id"])
                let exp: Double
                if let n = cur["expire_at"] as? NSNumber { exp = n.doubleValue }
                else if let s = cur["expire_at"] as? String, let v = Double(s) { exp = v }
                else { exp = 0 }
                if !t.isEmpty && !uid.isEmpty {
                    let device = dev.isEmpty ? fallbackDevice : dev
                    credLock.lock()
                    cachedUID = uid
                    cachedToken = t
                    cachedDevice = device
                    cachedExpireAt = exp > 0 ? exp : now + 3600
                    credLock.unlock()
                    return Creds(uid: uid, token: t, device: device)
                }
            }
        }
        credLock.lock()
        let fallback = Creds(uid: cachedUID, token: cachedToken, device: cachedDevice)
        credLock.unlock()
        return fallback
    }

    private static let rsaKeyBase64 = "MIICaAIBAAKBhAC/CqGWElxuCB+Cq35tdhmw+g85pmlSNTsQUOCaW2867pH27S/4pb3tG3UdZpfH15daSCtgHljL2Z1NkzoYRTtBpc4hieRfPH1hQFJxWe1jYc7bk626cxEHue0o8rAK9demLOcXMh75u8kXrI9hLZRhXESfhTni4pn9+xSQrfWSPdaGaQIDAQABAoGDcByRDzzfOUNTGqABpcM0+IMHBFIAZNoQO1b7OBqIgBEZX8t553V8q/T9Ga/nSsPecoD/03x7p8WhZrEL2spmJ/RRdFIyAefvizVS9g7fgGGcrOqCVOZDzljmzeXib0VTvCv7C1O7yRD7GvILmbBGD5x5Om7UOMBD1xkyIWPgIGigegECQg5KbnObNBw+lo4rJgAgo9tZk3EoCV6Kd1KPUAbiOmKw3d/jBsCYdhH9MkY9CpQUsDL58kG9ZejuyooKSpRGnhz5kQJCDV5CI0lAamFHjxurn2n63MDQnAAGOKYf+9D1K22IcyoU24sU7f2Ay41Nzg4lL6O+8MWoK/z8s3W3QXml5++8XhNZAkFlinlE9oZOKmmZwv0/6qxc6R276b6pAzTUa3k1cD9q/02GhJp14NkQ+QNAEHoZtOZFT7cJZbm4XwDD1lwVNbBCMQJCC+L+aCXgUzdAy+1Mw6kW2WfRloUnAwQkeGMrPXxd0hlfBoA7EgtRlK2Gu2w0gJHXXHxEtyhzApfvZRboAL5Y/kWxAkID2hMfBEiXoYQTNuuEHTjbCGQJF/yLCxuOXNrWrmCXF3o3rsXJCoTVKkVFIK96LsF0maE2w0xIWh7GiB3MBLlEdlc="

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    private static let sessionKey: SecKey? = {
        guard let data = Data(base64Encoded: rsaKeyBase64) else { return nil }
        let attrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrKeySizeInBits as String: 2048
        ]
        var err: Unmanaged<CFError>?
        return SecKeyCreateWithData(data as CFData, attrs as CFDictionary, &err)
    }()

    private static func common() -> [(String, String)] {
        [("nns_user_agent", "nn_phone/android_phone/1.0.0"),
         ("nns_tag", "29"),
         ("nns_output_type", "json"),
         ("nns_version", "9.12.17.android_Koznak_release")]
    }

    private static func auth(_ pairs: inout [(String, String)], creds: Creds) {
        let ms = String(Int64(Date().timeIntervalSince1970 * 1000))
        pairs.append(("nns_user_id", creds.uid))
        pairs.append(("nns_webtoken", creds.token))
        pairs.append(("nns_mac_id", creds.device))
        pairs.append(("nns_device_id", creds.device))
        pairs.append(("systemTime", ms))
    }

    private static func jsonString(_ pairs: [(String, String)]) -> String {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\")
             .replacingOccurrences(of: "\"", with: "\\\"")
             .replacingOccurrences(of: "\n", with: "\\n")
             .replacingOccurrences(of: "\r", with: "\\r")
        }
        return "{" + pairs.map { "\"\(esc($0.0))\":\"\(esc($0.1))\"" }.joined(separator: ",") + "}"
    }

    private static func packKey4(_ params: [(String, String)]) -> String {
        guard let key = sessionKey else { return "" }
        let json = jsonString(params)
        guard let data = json.data(using: .utf8) else { return "" }
        var err: Unmanaged<CFError>?
        guard let sig = SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA1, data as CFData, &err) as Data? else { return "" }
        var packed = Data()
        packed.append(0)
        packed.append(UInt8(sig.count & 0xff))
        packed.append(UInt8((sig.count >> 8) & 0xff))
        packed.append(sig)
        packed.append(data)
        return packed.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func generateHash(_ params: [(String, String)]) -> String {
        let noHash: Set<String> = ["nns_token", "nns_user_id", "nns_mac_id", "nns_mac", "nns_smart_card_id", "nns_device_id", "nns_user_password", "nns_webtoken", "nns_epg_server", "nns_net_id", "nns_login_id", "nns_ex_data"]
        var str = ""
        for (k, v) in params where !noHash.contains(k) { str += "\(k)=\(v)&" }
        return AnimeCrypto.md5Hex(str)
    }

    private static func decode(_ cipher: String) -> String {
        var c = cipher.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        c = c.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let rem = c.count % 4
        if rem > 0 { c += String(repeating: "=", count: 4 - rem) }
        guard let raw = Data(base64Encoded: c), raw.count >= 3 else { return "" }
        let bytes = [UInt8](raw)
        let signLen = Int(bytes[1]) | (Int(bytes[2]) << 8)
        let start = 3 + signLen
        guard start <= bytes.count else { return "" }
        return String(data: Data(bytes[start...]), encoding: .utf8) ?? String(decoding: bytes[start...], as: UTF8.self)
    }

    private static func queryString(_ pairs: [(String, String)]) -> String {
        pairs.map { pair in
            let k = pair.0.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? pair.0
            let v = pair.1.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? pair.1
            return "\(k)=\(v)"
        }.joined(separator: "&")
    }

    private static func httpGet(_ url: String, host: String? = nil) async -> String {
        guard let u = URL(string: url) else { return "" }
        var req = URLRequest(url: u)
        req.timeoutInterval = 20
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        req.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
        if let host { req.setValue(host, forHTTPHeaderField: "Host") }
        guard let (data, _) = try? await session.data(for: req) else { return "" }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    private static func apiGet(_ pairs: [(String, String)]) async -> [String: Any] {
        let creds = await credentials()
        var full = pairs
        auth(&full, creds: creds)
        let text = await httpGet(n39 + "?" + queryString(full))
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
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

    private static func img(_ it: [String: Any]) -> String {
        for k in ["img_v", "img_normal", "img_h", "img_s", "img_big", "img_small"] {
            let v = str(it[k])
            if !v.isEmpty { return v }
        }
        return ""
    }

    private static func scoreText(_ any: Any?) -> String {
        let s = str(any)
        guard let v = Double(s), v > 0, v.isFinite else { return "" }
        let rounded = (v * 10).rounded() / 10
        return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), rounded)
    }

    private static func yearText(_ any: Any?) -> String {
        let s = str(any)
        if s.count >= 4, let y = Int(s.prefix(4)) { return String(y) }
        return s
    }

    private static func fmtList(_ rows: [[String: Any]]) -> [AnimeItem] {
        var out: [AnimeItem] = []
        for it in rows {
            let id = str(it["id"]).isEmpty ? str(it["video_id"]) : str(it["id"])
            let name = str(it["name"])
            guard !id.isEmpty, !name.isEmpty else { continue }
            let arg = it["arg_list"] as? [String: Any] ?? [:]
            var remark = str(arg["kind"])
            if remark.isEmpty { remark = str(it["kind"]) }
            let year = yearText(arg["online_time"] ?? it["online_time"] ?? it["year"])
            let area = str(arg["area"]).isEmpty ? str(it["area"]) : str(arg["area"])
            var score = scoreText(arg["user_score"])
            if score.isEmpty || score == "0.0" { score = scoreText(arg["douban_score"]) }
            if score.isEmpty { score = scoreText(it["score"]) }
            out.append(AnimeItem(id: id, name: name, pic: img(it), remark: remark,
                                 year: year, area: area, cid: "", score: score))
        }
        return out
    }

    private static func extractList(_ data: [String: Any]) -> [[String: Any]] {
        if let l = data["l"] as? [String: Any], let il = l["il"] as? [[String: Any]] { return il }
        if let il = data["il"] as? [[String: Any]] { return il }
        if let item = data["item"] as? [[String: Any]] { return item }
        return []
    }

    static func categories() -> [AnimeChannel] {
        [
            AnimeChannel(id: "kznktv", name: "电视剧", types: [], areas: [], years: []),
            AnimeChannel(id: "kznkmovie", name: "电影", types: [], areas: [], years: []),
            AnimeChannel(id: "shorttelplay", name: "短剧", types: [], areas: [], years: []),
            AnimeChannel(id: "kznkVIP", name: "VIP", types: [], areas: [], years: []),
            AnimeChannel(id: "dongman", name: "动漫", types: [], areas: [], years: []),
            AnimeChannel(id: "kznkmx", name: "明星", types: [], areas: [], years: []),
            AnimeChannel(id: "kznksy", name: "综艺", types: [], areas: [], years: [])
        ]
    }

    private static func catPair(_ channel: String) -> (String, String) {
        switch channel {
        case "kznkmovie": return ("kznkmovie", "1000")
        case "shorttelplay": return ("shorttelplay", "1000")
        case "kznkVIP": return ("kznkVIP", "1000")
        case "dongman": return ("dongman", "1000")
        case "kznkmx": return ("kznkmx", "1000")
        case "kznksy": return ("kznksy", "1000003")
        default: return ("kznktv", "1000")
        }
    }

    static func videos(channel: String, page: Int, filters: AnimeFilters) async throws -> (items: [AnimeItem], total: Int) {
        let channelID = categories().contains { $0.id == channel } ? channel : "kznktv"
        let c = catPair(channelID)
        let label = filters.type.allSatisfy({ $0.isNumber }) ? filters.type : ""
        var params = common()
        params += [("nns_func", "get_media_assets_item_by_labels_v2"),
                   ("nns_page_size", "18"),
                   ("nns_page_index", String(max(0, page - 1))),
                   ("nns_media_assets_id", c.0),
                   ("nns_video_type", "0"),
                   ("nns_video_label_id", label),
                   ("nns_category_id", c.1),
                   ("nns_sort_type", "time")]
        let data = await apiGet(params)
        let rows = extractList(data)
        let items = fmtList(rows)
        var total = items.count
        if let l = data["l"] as? [String: Any], let pc = l["page_ctrl"] as? [String: Any] {
            total = max(total, int(pc["total_rows"]))
        }
        if total <= items.count && items.count >= 18 { total = page * 18 + 18 }
        return (items, total)
    }

    static func search(key: String, page: Int) async throws -> [AnimeItem] {
        let wd = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard wd.count >= 2 else { return [] }
        let cats = "kznkmovie#1000|kznksy#1000003|kznkse#1000|kznkjl#1000|kznksh#1000|kznkyc#1000|kznktv#1000|kznkzy#1000|kznkxp#1000|kznkmusic#1000|kznkdm#1000|kznkyx#1000|kznkwd#1000|kznkmeishi#1000|kznkmn#1000|kznkms#1000|kznkly#1000|kznkyd#1000|kznkqwys#1000|kznkgx#1000|kznkwdy#1000|teleplay#1000|shijiebei#1000|shaoer#1000|wsewy#1000|koznakdongman#1000|kznkcartoonteleplay#1000|koznakcharge#1000|dianyingxg#1000|redianye#1000|mafruz#1000|kznkmx#1000|dongman#1000|koznakxiaomingxing#1000|kznkdsjfl#1000|kinoaiqing#1000|8888888#1000|HD#1000|koznaktest#1000|kznkVIP#1000|kznkygp#1000|zongyi#1000|wangluoju#1000|kznkyinyue#1000|shorttelplay#1000|shortPlay#1000"
        var params = common()
        params += [("nns_func", "search_media_assets_item_v2"),
                   ("nns_media_assets_category_id", cats),
                   ("nns_page_size", "18"),
                   ("nns_video_type", "0"),
                   ("nns_search_type", "name_likechar|pinyin_likechar|en_likechar|name_alias"),
                   ("nns_page_index", String(max(0, page - 1))),
                   ("nns_search_key", wd)]
        let data = await apiGet(params)
        var rows: [[String: Any]] = []
        if let item = data["item"] as? [[String: Any]] { rows = item }
        else if let l = data["l"] as? [String: Any], let il = l["il"] as? [[String: Any]] { rows = il }
        else if let il = data["il"] as? [[String: Any]] { rows = il }
        return fmtList(rows)
    }

    private static func playerURL(videoID: String, index: Int, quality: String) async -> String {
        for attempt in 0..<2 {
            let creds = await credentials(force: attempt > 0)
            let ms = String(Int64(Date().timeIntervalSince1970 * 1000))
            let params: [(String, String)] = [
                ("nns_video_id", videoID),
                ("nns_video_type", "0"),
                ("nns_video_index", String(index)),
                ("nns_clt_data", "nud="),
                ("nns_quality", quality),
                ("nns_user_agent", "nn_phone/android_phone/1.0.0"),
                ("nns_tag", "29"),
                ("nns_version", "9.12.17.android_Koznak_release"),
                ("nns_user_id", creds.uid),
                ("nns_webtoken", creds.token),
                ("systemTime", ms),
                ("nns_mac_id", creds.device),
                ("nns_device_id", creds.device)
            ]
            let pack = packKey4(params)
            guard !pack.isEmpty else { return "" }
            var hashParams = params
            hashParams.append(("nns_output_type", "json"))
            hashParams.append(("nns_func", "check_auth_and_get_media_by_media"))
            let hash = generateHash(hashParams)
            let enc = pack.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? pack
            let url = n51 + "?Pack=" + enc + "&Hash=" + hash + "&Codec=10041004&nns_output_type=json&nns_func=check_auth_and_get_media_by_media"
            let body = await httpGet(url, host: "aaa.koznak.tv:88")
            let plain = decode(body)
            guard let data = plain.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let u = obj["playurl"] as? String, !u.isEmpty { return u }
            if let video = obj["video"] as? [String: Any],
               let idx = video["index"] as? [String: Any],
               let media = idx["media"] as? [String: Any],
               let u = media["url"] as? String, !u.isEmpty { return u }
            // 判断是否为会员 token 失效，触发下一轮强制刷新
            let reason = str((obj["result"] as? [String: Any])?["reason"])
            let state = str((obj["result"] as? [String: Any])?["state"])
            if attempt == 0 && (state == "9" || reason.contains("TOKEN") || reason.contains("token")) {
                continue
            }
            return ""
        }
        return ""
    }

    private static let playCacheLock = NSLock()
    private static var playCache: [String: String] = [:]

    private static func resolveEpisode(videoID: String, index: Int) async -> String {
        let cacheKey = "\(videoID)#\(index)"
        playCacheLock.lock()
        if let hit = playCache[cacheKey] {
            playCacheLock.unlock()
            return hit
        }
        playCacheLock.unlock()
        for q in ["SD", "HD", "STD"] {
            let u = await playerURL(videoID: videoID, index: index, quality: q)
            if !u.isEmpty {
                playCacheLock.lock()
                playCache[cacheKey] = u
                playCacheLock.unlock()
                return u
            }
        }
        return ""
    }

    /// 播放器按需解析单集地址，详情页不再预请求全部集数
    static func resolvePlayURL(videoID: String, index: Int) async throws -> String {
        let u = await resolveEpisode(videoID: videoID, index: index)
        guard !u.isEmpty else { throw AnimeError.message("Koznak 播放地址获取失败") }
        return u
    }

    static func detail(id: String) async throws -> AnimeDetail {
        var params = common()
        params += [("nns_func", "get_video_info_v3"),
                   ("nns_more_language", "xj_uygur"),
                   ("nns_video_id", id),
                   ("nns_video_type", "0")]
        let data = await apiGet(params)
        guard let info = data["i"] as? [String: Any], !info.isEmpty else {
            throw AnimeError.message("Koznak 详情不存在")
        }
        let arg = info["arg_list"] as? [String: Any] ?? [:]
        let vod = arg["vod_info"] as? [String: Any] ?? [:]
        let name = str(info["name"])
        let pic = img(info)
        var count = int(vod["index_count"])
        if count <= 0 { count = int(vod["video_new_index"]) }
        if count <= 0 { count = 1 }
        var episodes: [String] = []
        if count > 1 {
            for i in 0..<count { episodes.append("\(i + 1) - قىسىم") }
        } else {
            episodes = ["HD"]
        }
        // 详情页只返回懒解析标记，点击播放时再由播放器请求 N51 获取直链，避免集数多时详情加载缓慢
        let urls = (0..<episodes.count).map { "koznak://\(id)/\($0)" }
        var meta: [String] = []
        for k in ["kind", "area", "show_time"] {
            let v = str(vod[k])
            if !v.isEmpty { meta.append(v) }
        }
        let parts: [AnimePart] = episodes.isEmpty ? [] : [
            AnimePart(play: "koznak", playZh: "كۆزنەك-超清(高清)", episodes: episodes, directURLs: urls)
        ]
        var score = scoreText(vod["user_score"])
        if score.isEmpty || score == "0.0" { score = scoreText(vod["douban_score"]) }
        return AnimeDetail(id: id, name: name, pic: pic, year: yearText(vod["show_time"]), area: str(vod["area"]),
                           remark: meta.joined(separator: " · "), actor: str(vod["actor"]),
                           director: str(vod["director"]), content: str(vod["summary"]), parts: parts, score: score)
    }
}
