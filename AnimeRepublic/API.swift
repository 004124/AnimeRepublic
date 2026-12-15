import Foundation

final class TrustAllDelegate: NSObject, URLSessionDelegate {
    func urlSession(_ session: URLSession,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

final class APIClient {
    static let shared = APIClient()

    private let APPID = "4150439554430627"
    private let REQ_VERSION = "2024-09-24"
    private let REQ_KEY = "ziISjqkXPsGUMRNGyWigxDGtJbfTdcGv"
    private let REQ_IV = "WonrnVkxeIxDcFbv"
    private let MD5_KEY = "UY9kxQEtk8Dn08Kr"
    private let MD5_IV = "J5jQnzGVRfCe4CUk"

    private let PLAY_API = "http://jxbfdm.cenmo.fun/?md5="
    private let PLAY_PATH = "/"
    private let PLAY_KEY = "EV330AVbUcpZz5csLp6k8g4XYAqlbWG"
    private let PLAY_EXPIRE = 600
    private let AUTH_KEY = "T8qW2mN6rY4pLc9V"
    private let PROOF_KEY = "C6rX9mQ2tV7pLs4N"
    private let PROBE_KEY = "522828731F1A016B"
    private let CHECK_KEY = "522828731F1A016B"

    private let lock = NSLock()
    private var qualityCache: [String: (TimeInterval, [String])] = [:]
    private let qualityTTL: TimeInterval = 1800

    private let delegate = TrustAllDelegate()
    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 30
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpCookieStorage = nil
        cfg.httpShouldSetCookies = false
        return URLSession(configuration: cfg, delegate: delegate, delegateQueue: nil)
    }()

    var baseURL: String {
        get {
            let v = UserDefaults.standard.string(forKey: "api_base") ?? ""
            let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? "https://bkbfdm.cenmo.fun" : t
        }
        set { UserDefaults.standard.set(newValue, forKey: "api_base") }
    }

    var mirrorHost: String {
        get {
            let v = UserDefaults.standard.string(forKey: "mirror_host") ?? ""
            let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? "m3bkbfdm.hzhcbkj.cn" : t
        }
        set { UserDefaults.standard.set(newValue, forKey: "mirror_host") }
    }

    // MARK: - 基础请求

    private func cleanBase() -> String {
        var b = baseURL
        while b.hasSuffix("/") { b.removeLast() }
        return b
    }

    private func decodeEnvelope(_ text: String) throws -> [String: Any] {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { throw AnimeError.badResponse("接口返回为空") }
        var jsonData: Data
        if t.hasPrefix("{") {
            jsonData = Data(t.utf8)
        } else {
            let parts = t.components(separatedBy: ".")
            guard parts.count == 2 else { throw AnimeError.badResponse("接口返回无效密文") }
            guard let key = Crypt.rsaSessionKey(parts[0]) else { throw AnimeError.badResponse("会话密钥解密失败") }
            let cipher = Data(base64Encoded: parts[1], options: .ignoreUnknownCharacters) ?? Data()
            guard let plain = Crypt.aesDecrypt(cipher, key: key, iv: Data(key.reversed())),
                  let s = String(data: plain, encoding: .utf8) else {
                throw AnimeError.badResponse("响应体解密失败")
            }
            jsonData = Data(s.utf8)
        }
        guard let obj = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            throw AnimeError.badResponse("响应不是 JSON 对象")
        }
        if let code = intValue(obj["code"]), code != 20000 {
            let msg = (obj["message"] as? String) ?? (obj["msg"] as? String) ?? "接口错误 \(code)"
            throw AnimeError.api(msg)
        }
        return obj
    }

    func api(_ path: String, _ params: [String: Any] = [:]) async throws -> [String: Any] {
        let base = cleanBase()
        guard var comps = URLComponents(string: base + path) else {
            throw AnimeError.badResponse("接口地址无效")
        }
        let qs: [URLQueryItem] = params.compactMap { key, value in
            let s = String(describing: value)
            if s.isEmpty { return nil }
            return URLQueryItem(name: key, value: s)
        }
        if !qs.isEmpty { comps.queryItems = qs }
        guard let url = comps.url else { throw AnimeError.badResponse("接口地址无效") }

        let ts = String(Int(Date().timeIntervalSince1970 * 1000))
        let plain = Data(("0.1.0-" + ts + "-3-1.0.0-win32").utf8).base64EncodedString()
        guard let authData = Crypt.aesEncrypt(Data(plain.utf8),
                                              key: Data(REQ_KEY.utf8),
                                              iv: Data(REQ_IV.utf8)) else {
            throw AnimeError.badResponse("认证头加密失败")
        }
        let auth = authData.base64EncodedString()
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(REQ_VERSION, forHTTPHeaderField: "x-version")
        req.setValue(APPID, forHTTPHeaderField: "appid")
        req.setValue("3", forHTTPHeaderField: "system")
        req.setValue(base, forHTTPHeaderField: "requrl")
        req.setValue(ts, forHTTPHeaderField: "ts")
        req.setValue(auth, forHTTPHeaderField: "authentication")
        req.setValue(API_UA, forHTTPHeaderField: "User-Agent")

        let (data, _) = try await session.data(for: req)
        guard let text = String(data: data, encoding: .utf8) else {
            throw AnimeError.badResponse("响应解码失败")
        }
        return try decodeEnvelope(text)
    }

    // MARK: - 页面数据

    func fetchChannels() async throws -> [Channel] {
        let j = try await api("/pc/channel", ["top-level": "true"])
        let rows = (j["data"] as? [[String: Any]]) ?? (j["list"] as? [[String: Any]]) ?? []
        var out: [Channel] = []
        for row in rows {
            let cid = strValue(row["id"])
            let name = strValue(row["name"])
            if cid.isEmpty || name.isEmpty { continue }
            let types = (row["types"] as? [Any])?.compactMap { $0 as? String } ?? []
            let years = (row["years"] as? [Any])?.compactMap { $0 as? String } ?? []
            let areas = (row["areas"] as? [Any])?.compactMap { $0 as? String } ?? []
            out.append(Channel(id: cid, name: name, types: types, years: years, areas: areas))
        }
        return out
    }

    func fetchVideos(channel: String,
                     page: Int,
                     limit: Int = 24,
                     type: String = "",
                     area: String = "",
                     year: String = "",
                     sort: String = "time") async throws -> (items: [VideoItem], total: Int) {
        var params: [String: Any] = [
            "page": page,
            "limit": limit,
            "sort": sort,
        ]
        if !channel.isEmpty { params["channel"] = channel }
        if !type.isEmpty { params["type"] = type }
        if !area.isEmpty { params["area"] = area }
        if !year.isEmpty { params["year"] = year }
        let j = try await api("/pc/video/list", params)
        let d = (j["data"] as? [String: Any]) ?? [:]
        let raw = (d["items"] as? [[String: Any]]) ?? []
        let total = intValue(d["total"]) ?? raw.count
        return (raw.compactMap { parseItem($0) }, total)
    }

    func search(_ key: String, page: Int) async throws -> [VideoItem] {
        let j = try await api("/pc/video/search", ["key": key, "page": page, "limit": 20])
        let d = (j["data"] as? [String: Any]) ?? [:]
        let raw = (d["items"] as? [[String: Any]]) ?? (d["list"] as? [[String: Any]]) ?? []
        return raw.compactMap { parseItem($0) }
    }

    func fetchDetail(_ vid: String) async throws -> VideoDetail? {
        let j = try await api("/pc/video/detail", ["id": vid])
        guard let d = j["data"] as? [String: Any], !d.isEmpty else { return nil }
        var parts: [Part] = []
        for p in (d["parts"] as? [[String: Any]]) ?? [] {
            let play = strValue(p["play"])
            let zhRaw = strValue(p["play_zh"])
            let zh = zhRaw.isEmpty ? (play.isEmpty ? "线路" : play) : zhRaw
            let eps = (p["part"] as? [Any])?.map { strValue($0) }.filter { !$0.isEmpty } ?? []
            if play.isEmpty || eps.isEmpty { continue }
            parts.append(Part(play: play, playZh: zh, eps: eps))
        }
        return VideoDetail(
            id: vid,
            name: strValue(d["name"]),
            pic: strValue(d["pic"]),
            year: strValue(d["year"]),
            area: strValue(d["area"]),
            remarks: strValue(d["continu"]).isEmpty ? strValue(d["title"]) : strValue(d["continu"]),
            actor: strValue(d["actor"]),
            director: strValue(d["director"]),
            content: stripHTML(strValue(d["content"])),
            type: strValue(d["type"]),
            parts: parts
        )
    }

    private func parseItem(_ it: [String: Any]) -> VideoItem? {
        let vid = strValue(it["id"])
        if vid.isEmpty { return nil }
        return VideoItem(
            id: vid,
            name: strValue(it["name"]),
            pic: strValue(it["pic"]),
            remarks: strValue(it["continu"]),
            year: strValue(it["year"]),
            area: strValue(it["area"]),
            type: strValue(it["type"])
        )
    }

    // MARK: - 播放

    func episodeToken(vid: String, play: String, ep: String) async throws -> String {
        let j = try await api("/pc/video/play", ["id": vid, "play": play, "part": ep])
        let rows = (j["data"] as? [[String: Any]]) ?? []
        for row in rows {
            let u = strValue(row["url"])
            if !u.isEmpty { return u }
        }
        return ""
    }

    private func nonce(_ n: Int) -> String {
        let chars = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        var s = ""
        for _ in 0..<n {
            s.append(chars[Int.random(in: 0..<chars.count)])
        }
        return s
    }

    private func signParams() -> String {
        let expireAt = Int(Date().timeIntervalSince1970) + PLAY_EXPIRE
        let rnd = nonce(16)
        let digest = Crypt.md5("\(PLAY_PATH)-\(expireAt)-\(rnd)-0-\(PLAY_KEY)")
        return "sign=\(expireAt)-\(rnd)-0-\(digest)"
    }

    private func clientHeader(md5Param: String,
                              authParam: String,
                              key: String,
                              binds: [String] = [],
                              expire: Int? = nil) -> String {
        let n = nonce(20)
        var seed = [PLAY_PATH, md5Param, authParam]
        var expireAt: Int? = nil
        if let exp = expire {
            let e = Int(Date().timeIntervalSince1970) + exp
            expireAt = e
            seed.append(String(e))
        }
        for b in binds { seed.append(b) }
        seed.append(n)
        seed.append(key)
        let digest = Crypt.md5(seed.joined(separator: "|"))
        if let e = expireAt {
            return "v1:\(e):\(n):\(digest)"
        }
        return "v1:\(n):\(digest)"
    }

    private func encryptMd5(_ md5Str: String) -> String? {
        let prefix = String(format: "%04d", Int.random(in: 0...9999))
        let scram = String(md5Str.lowercased().reversed())
        let chars = Array(scram)
        let guardStr = String(Crypt.md5("\(prefix):\(scram):\(MD5_KEY):\(MD5_IV)").prefix(2))
        let middle: String
        if chars.count >= 32 {
            middle = String(chars[0..<16]) + guardStr + String(chars[16..<32])
        } else {
            middle = guardStr + scram
        }
        let text = prefix + "-" + middle
        guard let data = Crypt.aesEncrypt(Data(text.utf8),
                                          key: Data(MD5_KEY.utf8),
                                          iv: Data(MD5_IV.utf8)) else { return nil }
        return data.base64EncodedString()
    }

    private func decField(_ b64: String) -> String {
        guard let data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) else { return "" }
        guard let plain = Crypt.aesDecrypt(data, key: Data(MD5_IV.utf8), iv: Data(MD5_KEY.utf8)) else { return "" }
        return String(data: plain, encoding: .utf8) ?? ""
    }

    func playAddrs(_ token: String) async throws -> [PlayAddr] {
        var src = token
        if src.hasPrefix("new-") { src.removeFirst(4) }
        if src.isEmpty { return [] }
        guard let ap = encryptMd5(src) else { throw AnimeError.badResponse("播放参数加密失败") }
        let au = signParams()
        let ha = clientHeader(md5Param: ap, authParam: au, key: AUTH_KEY, binds: [], expire: PLAY_EXPIRE)
        let hp = clientHeader(md5Param: ap, authParam: au, key: PROOF_KEY, binds: [ha], expire: nil)
        let hc = clientHeader(md5Param: ap, authParam: au, key: CHECK_KEY, binds: [ha, hp], expire: nil)

        let urlStr = PLAY_API + ap + "&" + au
        guard let url = URL(string: urlStr) else { throw AnimeError.badResponse("播放接口地址无效") }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 15
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        req.setValue("keep-alive", forHTTPHeaderField: "Connection")
        req.setValue(API_UA, forHTTPHeaderField: "User-Agent")
        req.setValue(ha, forHTTPHeaderField: "X-Goepp-Client-Auth")
        req.setValue(hp, forHTTPHeaderField: "X-Goepp-Client-Proof")
        req.setValue(PROBE_KEY, forHTTPHeaderField: "X-Goepp-Client-Probe")
        req.setValue(hc, forHTTPHeaderField: "X-Goepp-Client-Check")

        let (data, _) = try await session.data(for: req)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let d = obj["data"] as? [String: Any],
              let raw = d["playAddr"] as? [[String: Any]] else {
            return []
        }
        var out: [PlayAddr] = []
        let mirror = mirrorHost
        for pa in raw {
            let addr = decField(strValue(pa["addr"]))
            let dom = decField(strValue(pa["m3u8FileDomain"]))
            var url = dom + addr
            url = url.replacingOccurrences(of: "play.ddmm.hzhcbkj.cn", with: mirror)
            url = url.replacingOccurrences(of: "new.ddmm.hzhcbkj.cn", with: mirror)
            if !url.hasPrefix("http") || addr.isEmpty { continue }
            let desc = strValue(pa["desc"]).trimmingCharacters(in: .whitespacesAndNewlines)
            out.append(PlayAddr(
                desc: desc.isEmpty ? "默认" : desc,
                title: strValue(pa["title"]),
                url: url,
                codec: strValue(pa["vcodec"]),
                fmt: strValue(pa["format"])
            ))
        }
        out.sort { qualityRank($0.desc) > qualityRank($1.desc) }
        return out
    }

    func qualityRank(_ desc: String) -> Int {
        let text = desc.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let table: [(String, Int)] = [
            ("2160", 2160), ("4k", 2160), ("2k", 1440), ("1440", 1440),
            ("1080", 1080), ("720", 720), ("540", 540), ("480", 480), ("360", 360)
        ]
        for (k, v) in table {
            if text.contains(k) { return v }
        }
        return 0
    }

    /// 探测一条线路有哪些画质（采样首集和末集，缓存半小时）。
    func probeQuals(vid: String, play: String, eps: [String]) async -> [String] {
        guard let first = eps.first else { return [] }
        let key = "\(vid)|\(play)"
        lock.lock()
        if let hit = qualityCache[key], Date().timeIntervalSince1970 - hit.0 < qualityTTL {
            let cached = hit.1
            lock.unlock()
            return cached
        }
        lock.unlock()

        var picks = [first]
        if let last = eps.last, last != first { picks.append(last) }
        var found: [String: Int] = [:]
        for ep in picks {
            do {
                let token = try await episodeToken(vid: vid, play: play, ep: ep)
                if token.isEmpty { continue }
                let addrs = try await playAddrs(token)
                for a in addrs {
                    found[a.desc] = qualityRank(a.desc)
                }
            } catch {
                // 单集探测失败忽略，继续其它采样
            }
        }
        let out = found.keys.sorted { (found[$0] ?? 0) > (found[$1] ?? 0) }
        lock.lock()
        qualityCache[key] = (Date().timeIntervalSince1970, out)
        lock.unlock()
        return out
    }

    func clearQualityCache() {
        lock.lock()
        qualityCache.removeAll()
        lock.unlock()
    }
}

func strValue(_ v: Any?) -> String {
    if v == nil || v is NSNull { return "" }
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return String(describing: v!)
}

func intValue(_ v: Any?) -> Int? {
    if let i = v as? Int { return i }
    if let n = v as? NSNumber { return n.intValue }
    if let s = v as? String { return Int(s) }
    return nil
}

func stripHTML(_ html: String) -> String {
    var s = html
    s = s.replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
    s = s.replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
    s = s.replacingOccurrences(of: "<br />", with: "\n", options: .caseInsensitive)
    if let re = try? NSRegularExpression(pattern: "<[^>]+>", options: []) {
        s = re.stringByReplacingMatches(in: s, options: [], range: NSRange(s.startIndex..., in: s), withTemplate: "")
    }
    s = s.replacingOccurrences(of: "&nbsp;", with: " ")
    s = s.replacingOccurrences(of: "&amp;", with: "&")
    s = s.replacingOccurrences(of: "&quot;", with: "\"")
    return s.trimmingCharacters(in: .whitespacesAndNewlines)
}
