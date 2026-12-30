import Foundation
import CommonCrypto
import UIKit
import CoreImage

// MARK: - 网易云音乐数据模型

struct NeteaseSong: Identifiable, Hashable {
    let id: String
    let name: String
    let artist: String
    let album: String
    let pic: String
    let duration: Int // 毫秒
    let fee: Int
    var artistId: String = ""
    var playCount: Int = 0

    var displayTitle: String {
        artist.isEmpty ? name : "\(name) - \(artist)"
    }
}

struct NeteaseArtist: Identifiable, Hashable {
    let id: String
    var name: String
    var alias: String
    var pic: String
    var fansCount: Int
    var onlineCount: Int
    var briefDesc: String
    var musicSize: Int
    var albumSize: Int

    init(id: String, name: String, alias: String = "", pic: String = "",
         fansCount: Int = 0, onlineCount: Int = 0, briefDesc: String = "",
         musicSize: Int = 0, albumSize: Int = 0) {
        self.id = id
        self.name = name
        self.alias = alias
        self.pic = pic
        self.fansCount = fansCount
        self.onlineCount = onlineCount
        self.briefDesc = briefDesc
        self.musicSize = musicSize
        self.albumSize = albumSize
    }
}

struct NeteaseComment: Identifiable, Hashable {
    let id: String
    let nickname: String
    let avatar: String
    let content: String
    let time: TimeInterval
    let likedCount: Int
    let isHot: Bool
}

struct NeteasePlaylist: Identifiable, Hashable {
    let id: String
    let name: String
    let cover: String
    let trackCount: Int
    let creator: String
    var playCount: Int = 0
}

struct NeteaseAlbum: Identifiable, Hashable {
    let id: String
    let name: String
    let pic: String
    let artist: String
    let songCount: Int
}

struct NeteaseMV: Identifiable, Hashable {
    let id: String
    let name: String
    let pic: String
    let artist: String
    let playCount: Int
    let duration: Int
}

struct NeteaseProfile: Codable, Equatable {
    var userId: String
    var nickname: String
    var avatarUrl: String
}

private func ncmStr(_ any: Any?) -> String {
    if let s = any as? String { return s }
    if let n = any as? NSNumber { return n.stringValue }
    return ""
}

private func ncmInt(_ any: Any?) -> Int {
    if let n = any as? NSNumber { return n.intValue }
    if let s = any as? String { return Int(s) ?? 0 }
    return 0
}

private func ncmHTTPS(_ raw: String) -> String {
    if raw.isEmpty { return "" }
    if raw.hasPrefix("//") { return "https:" + raw }
    if raw.hasPrefix("http://") { return "https://" + raw.dropFirst(7) }
    return raw
}

// MARK: - 网易云音乐会话 / API 客户端（基于 eapi 协议）

final class NeteaseSession: ObservableObject {
    static let shared = NeteaseSession()

    @Published private(set) var profile: NeteaseProfile?
    @Published private(set) var isLoggedIn: Bool = false
    @Published private(set) var pendingVerifyURL: String?
    @Published var remoteBase: String = ""

    private var cookies: [String: String] = [:]
    private let deviceId: String
    private let nmtid: String
    private let defaults = UserDefaults.standard
    private static let cookieKey = "anime.netease.cookie"
    private static let profileKey = "anime.netease.profile"
    private static let deviceKey = "anime.netease.deviceId"
    private static let remoteBaseKey = "anime.netease.remoteBase"
    private static let adminCookieAppliedKey = "anime.netease.adminCookieApplied"

    private let session: URLSession
    private let userAgent = "NeteaseMusic 9.0.90/5038 (iPhone; iOS 16.2; zh_CN)"

    private init() {
        if let saved = defaults.string(forKey: Self.deviceKey), !saved.isEmpty {
            deviceId = saved
        } else {
            let newId = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            defaults.set(newId, forKey: Self.deviceKey)
            deviceId = newId
        }
        nmtid = "00O" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(38))

        if let savedCookie = defaults.string(forKey: Self.cookieKey), !savedCookie.isEmpty {
            for pair in savedCookie.split(separator: ";") {
                let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
                if parts.count == 2, !parts[0].isEmpty {
                    cookies[parts[0]] = parts[1]
                }
            }
        }
        if let data = defaults.data(forKey: Self.profileKey),
           let savedProfile = try? JSONDecoder().decode(NeteaseProfile.self, from: data) {
            profile = savedProfile
        }
        remoteBase = defaults.string(forKey: Self.remoteBaseKey) ?? ""
        isLoggedIn = cookies["MUSIC_U"] != nil

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 16
        config.timeoutIntervalForResource = 28
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        self.session = URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }

    private var activeRemoteBase: String {
        let value = remoteBase.isEmpty ? (UserDefaults.standard.string(forKey: Self.remoteBaseKey) ?? "") : remoteBase
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func setRemoteBase(_ raw: String) {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") { value.removeLast() }
        if !value.isEmpty && !value.lowercased().hasPrefix("http") { value = "http://" + value }
        UserDefaults.standard.set(value, forKey: Self.remoteBaseKey)
        if Thread.isMainThread {
            remoteBase = value
        } else {
            DispatchQueue.main.async { [weak self] in self?.remoteBase = value }
        }
    }

    /// 应用后台远程配置下发的网易云 Cookie（管理员在后台统一配置）
    func applyAdminCookie(_ raw: String) async {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let last = UserDefaults.standard.string(forKey: Self.adminCookieAppliedKey) ?? ""
        if value == last { return }
        UserDefaults.standard.set(value, forKey: Self.adminCookieAppliedKey)
        if value.isEmpty {
            cookies.removeValue(forKey: "MUSIC_U")
            cookies.removeValue(forKey: "MUSIC_A")
            persistCookies()
            await MainActor.run { [weak self] in
                self?.profile = nil
                self?.isLoggedIn = false
                self?.pendingVerifyURL = nil
            }
            return
        }
        let normalized = value.contains("=") ? value : "MUSIC_U=\(value)"
        var parsed: [String: String] = [:]
        let cleaned = normalized
            .replacingOccurrences(of: "Cookie:", with: "", options: [.caseInsensitive])
            .replacingOccurrences(of: "\r", with: ";")
            .replacingOccurrences(of: "\n", with: ";")
        for pair in cleaned.split(separator: ";") {
            let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty {
                parsed[parts[0]] = parts[1]
            }
        }
        guard let musicU = parsed["MUSIC_U"], !musicU.isEmpty else {
            await MainActor.run { [weak self] in
                self?.isLoggedIn = false
                self?.profile = nil
            }
            return
        }
        cookies.removeValue(forKey: "MUSIC_U")
        cookies.removeValue(forKey: "MUSIC_A")
        for (k, v) in parsed { cookies[k] = v }
        persistCookies()
        await MainActor.run { [weak self] in
            self?.pendingVerifyURL = nil
            self?.isLoggedIn = true
        }
        _ = await refreshProfile()
    }

    private func mergeCookieString(_ raw: String) {
        var changed = false
        for pair in raw.split(separator: ";") {
            let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, !parts[0].isEmpty {
                cookies[parts[0]] = parts[1]
                changed = true
            }
        }
        guard changed else { return }
        persistCookies()
        let loggedIn = cookies["MUSIC_U"] != nil
        DispatchQueue.main.async { [weak self] in self?.isLoggedIn = loggedIn }
    }

    private func remoteCall(_ path: String, _ params: [String: String] = [:]) async throws -> [String: Any] {
        let base = activeRemoteBase
        var cleaned = path
        while cleaned.hasPrefix("/") { cleaned.removeFirst() }
        guard let baseURL = URL(string: base) else {
            throw AnimeError.message("自建 API 地址无效")
        }
        let targetURL = baseURL.appendingPathComponent(cleaned)
        guard var components = URLComponents(url: targetURL, resolvingAgainstBaseURL: false) else {
            throw AnimeError.message("自建 API 地址无效")
        }
        if !params.isEmpty {
            components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else {
            throw AnimeError.message("自建 API 地址无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 18
        request.setValue(cookieString(), forHTTPHeaderField: "Cookie")
        request.setValue("GreasyTV-iOS", forHTTPHeaderField: "User-Agent")
        let (body, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse {
            absorbCookies(from: http, url: url)
            if http.statusCode >= 400 {
                throw AnimeError.message("自建 API 返回 HTTP \(http.statusCode)")
            }
        }
        guard let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            throw AnimeError.message("自建 API 返回数据格式异常")
        }
        if let cookie = obj["cookie"] as? String, !cookie.isEmpty {
            mergeCookieString(cookie)
        }
        return obj
    }

    // MARK: Cookie / Header

    private func persistCookies() {
        let joined = cookies.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
        defaults.set(joined, forKey: Self.cookieKey)
    }

    private func persistProfile() {
        if let profile, let data = try? JSONEncoder().encode(profile) {
            defaults.set(data, forKey: Self.profileKey)
        } else {
            defaults.removeObject(forKey: Self.profileKey)
        }
    }

    private func cookieString() -> String {
        var c = cookies
        if c["os"] == nil { c["os"] = "iPhone OS" }
        if c["osver"] == nil { c["osver"] = "16.2" }
        if c["appver"] == nil { c["appver"] = "9.0.90" }
        if c["versioncode"] == nil { c["versioncode"] = "140" }
        if c["deviceId"] == nil { c["deviceId"] = deviceId }
        if c["channel"] == nil { c["channel"] = "distribution" }
        if c["buildver"] == nil { c["buildver"] = "20261227" }
        if c["resolution"] == nil { c["resolution"] = "1920x1080" }
        if c["NMTID"] == nil { c["NMTID"] = nmtid }
        if c["__csrf"] == nil { c["__csrf"] = "" }
        return c.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }

    private func headerDict() -> [String: Any] {
        [
            "osver": "16.2",
            "deviceId": deviceId,
            "os": "iPhone OS",
            "appver": "9.0.90",
            "versioncode": "140",
            "mobilename": "",
            "buildver": "20261227",
            "resolution": "1920x1080",
            "__csrf": cookies["__csrf"] ?? "",
            "channel": "distribution",
            "requestId": "\(Int(Date().timeIntervalSince1970 * 1000))_\(Int.random(in: 0..<1000))",
            "NMTID": cookies["NMTID"] ?? nmtid
        ]
    }

    private func absorbCookies(from response: HTTPURLResponse, url: URL) {
        var found: [String: String] = [:]
        var fields: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            if let k = key as? String, let v = value as? String { fields[k] = v }
        }
        for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: url) {
            if !cookie.value.isEmpty { found[cookie.name] = cookie.value }
        }
        let regex = try? NSRegularExpression(pattern: "(?i)(MUSIC_U|MUSIC_A|MUSIC_R_U|__csrf|NMTID)=([^;,\\s]+)")
        for (key, value) in response.allHeaderFields {
            guard let k = key as? String, k.lowercased() == "set-cookie", let s = value as? String else { continue }
            let ns = s as NSString
            for m in regex?.matches(in: s, range: NSRange(location: 0, length: ns.length)) ?? [] where m.numberOfRanges >= 3 {
                found[ns.substring(with: m.range(at: 1))] = ns.substring(with: m.range(at: 2))
            }
        }
        guard !found.isEmpty else { return }
        for (k, v) in found { cookies[k] = v }
        persistCookies()
        let loggedIn = cookies["MUSIC_U"] != nil
        DispatchQueue.main.async { [weak self] in
            self?.isLoggedIn = loggedIn
        }
    }

    // MARK: eapi 加密请求

    private static func aesECBEncryptHex(_ text: String, key: String) -> String? {
        let data = Data(text.utf8)
        let keyData = Data(key.utf8)
        let outCapacity = data.count + kCCBlockSizeAES128
        var out = Data(count: outCapacity)
        var outLen = 0
        let status = out.withUnsafeMutableBytes { outBuf -> CCCryptorStatus in
            data.withUnsafeBytes { inBuf -> CCCryptorStatus in
                keyData.withUnsafeBytes { keyBuf -> CCCryptorStatus in
                    CCCrypt(CCOperation(kCCEncrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding | kCCOptionECBMode),
                            keyBuf.baseAddress, keyData.count,
                            nil,
                            inBuf.baseAddress, data.count,
                            outBuf.baseAddress, outCapacity, &outLen)
                }
            }
        }
        guard status == kCCSuccess else { return nil }
        return out.prefix(outLen).map { String(format: "%02X", $0) }.joined()
    }

    private static func jsonString(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: []),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    private static func eapiParams(path: String, body: [String: Any]) -> String? {
        let text = jsonString(body)
        let digest = AnimeCrypto.md5Hex("nobody\(path)use\(text)md5forencrypt")
        let payload = "\(path)-36cd479b6b5-\(text)-36cd479b6b5-\(digest)"
        return aesECBEncryptHex(payload, key: "e82ckenh8dichen8")
    }

    // MARK: weapi（网页端登录/验证码接口使用）

    private static let weapiMont = MontCtx(modulus: Big2048(hex: "e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725152b3ab17a876aea8a5aa76d2e417629ec4ee341f56135fccf695280104e0312ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d813cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7"))
    private static let weapiExponent = Big2048([65537])

    private static func weapiParams(_ body: [String: Any]) -> (params: String, encSecKey: String)? {
        let text = jsonString(body)
        guard let first = AnimeCrypto.aesEncryptBase64(text, key: "0CoJUm6Qyw8W8jud", iv: "0102030405060708") else {
            return nil
        }
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        let secret = String((0..<16).map { _ in alphabet[Int.random(in: 0..<alphabet.count)] })
        guard let params = AnimeCrypto.aesEncryptBase64(first, key: secret, iv: "0102030405060708") else {
            return nil
        }
        let reversed = Data(Array(secret.utf8.reversed()))
        let cipher = weapiMont.pow(Big2048(bytes: reversed), weapiExponent)
        let encSecKey = cipher.toBytes().suffix(128).map { String(format: "%02x", $0) }.joined()
        return (params, encSecKey)
    }

    private func weapiPost(_ path: String, _ data: [String: Any]) async throws -> [String: Any] {
        guard let encrypted = Self.weapiParams(data) else {
            throw AnimeError.message("网易云请求参数加密失败")
        }
        let suffix = path.hasPrefix("/api/") ? String(path.dropFirst(4)) : path
        let cleaned = suffix.hasPrefix("/") ? String(suffix.dropFirst()) : suffix
        guard let url = URL(string: "https://music.163.com/weapi/" + cleaned) else {
            throw AnimeError.message("网易云接口地址无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 16
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36 Edg/124.0.0.0", forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        request.setValue("https://music.163.com", forHTTPHeaderField: "Origin")
        request.setValue(cookieString(), forHTTPHeaderField: "Cookie")
        let paramsEncoded = encrypted.params.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? encrypted.params
        request.httpBody = Data("params=\(paramsEncoded)&encSecKey=\(encrypted.encSecKey)".utf8)
        let (responseData, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse {
            absorbCookies(from: http, url: url)
            if http.statusCode >= 400 {
                throw AnimeError.message("网易云返回 HTTP \(http.statusCode)")
            }
        }
        guard let obj = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
            throw AnimeError.message("网易云返回数据格式异常")
        }
        return obj
    }

    func post(_ path: String, _ data: [String: Any] = [:]) async throws -> [String: Any] {
        var payload = data
        payload["header"] = headerDict()
        guard let params = Self.eapiParams(path: path, body: payload) else {
            throw AnimeError.message("网易云请求参数加密失败")
        }
        let suffix = path.hasPrefix("/api/") ? String(path.dropFirst(4)) : path
        guard let url = URL(string: "https://interfacepc.music.163.com/eapi" + suffix) else {
            throw AnimeError.message("网易云接口地址无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 16
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(cookieString(), forHTTPHeaderField: "Cookie")
        request.httpBody = Data("params=\(params)".utf8)

        let (responseData, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse {
            absorbCookies(from: http, url: url)
            if http.statusCode >= 400 {
                throw AnimeError.message("网易云返回 HTTP \(http.statusCode)")
            }
        }
        guard let obj = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
            throw AnimeError.message("网易云返回数据格式异常")
        }
        return obj
    }

    private static func checkCode(_ obj: [String: Any], fallback: String) throws {
        let code = ncmInt(obj["code"])
        if code != 200 {
            if code == 301 { throw AnimeError.message(L("网易云需要登录账号")) }
            if code == -462 {
                let block = ((obj["data"] as? [String: Any])?["blockText"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                throw AnimeError.message(block.isEmpty ? L("网易云触发安全验证，请尝试验证码登录或稍后重试") : block)
            }
            var message = ncmStr(obj["message"])
            if message.isEmpty { message = ncmStr(obj["msg"]) }
            if message.isEmpty, let data = obj["data"] as? [String: Any] {
                let block = ncmStr(data["blockText"]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !block.isEmpty { message = block }
            }
            if message.isEmpty { message = "\(fallback)（code \(code)）" }
            throw AnimeError.message(message)
        }
    }

    private func captureVerifyURL(_ obj: [String: Any]) {
        let data = obj["data"] as? [String: Any] ?? [:]
        var url = ncmStr(data["url"])
        if url.isEmpty {
            let verifyId = ncmStr(data["verifyId"])
            let verifyType = ncmStr(data["verifyType"])
            let token = ncmStr(data["verifyToken"])
            let params = data["params"] as? [String: Any] ?? [:]
            let eventId = ncmStr(params["event_id"])
            let sign = ncmStr(params["sign"])
            if !verifyId.isEmpty, !token.isEmpty {
                let p = "{\"sign\":\"\(sign)\",\"event_id\":\"\(eventId)\"}"
                let encoded = p.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? p
                url = "https://st.music.163.com/encrypt-pages?params=\(encoded)&verifyType=\(verifyType)&verifyId=\(verifyId)&verifyToken=\(token)"
            }
        }
        DispatchQueue.main.async { [weak self] in
            self?.pendingVerifyURL = url.isEmpty ? nil : url
        }
    }

    // MARK: 歌曲映射

    private static func mapSong(_ row: [String: Any], fallbackId: String = "") -> NeteaseSong? {
        let id = ncmStr(row["id"]).isEmpty ? fallbackId : ncmStr(row["id"])
        guard !id.isEmpty else { return nil }
        let name = ncmStr(row["name"])
        guard !name.isEmpty else { return nil }
        let artists = row["ar"] as? [[String: Any]] ?? row["artists"] as? [[String: Any]] ?? []
        let artist = artists.compactMap { ncmStr($0["name"]) }.filter { !$0.isEmpty }.joined(separator: " / ")
        let artistId = artists.isEmpty ? "" : ncmStr(artists[0]["id"])
        let album = row["al"] as? [String: Any] ?? row["album"] as? [String: Any] ?? [:]
        let albumName = ncmStr(album["name"])
        let pic = ncmHTTPS(ncmStr(album["picUrl"]).isEmpty ? ncmStr(row["picUrl"]) : ncmStr(album["picUrl"]))
        let duration = ncmInt(row["dt"]) > 0 ? ncmInt(row["dt"]) : ncmInt(row["duration"])
        let fee = ncmInt(row["fee"])
        let playCount = max(ncmInt(row["playCount"]), max(ncmInt(row["pc"]), ncmInt(row["pop"])))
        return NeteaseSong(id: id, name: name, artist: artist, album: albumName, pic: pic, duration: duration, fee: fee,
                           artistId: artistId, playCount: playCount)
    }

    private static func mapArtist(_ row: [String: Any]) -> NeteaseArtist? {
        let id = ncmStr(row["id"])
        let name = ncmStr(row["name"])
        guard !id.isEmpty, !name.isEmpty else { return nil }
        let aliasRows = row["alias"] as? [Any] ?? []
        let aliases = aliasRows.compactMap { ncmStr($0) }.filter { !$0.isEmpty }
        let trans = ncmStr(row["trans"])
        var aliasText = aliases.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " / ")
        if aliasText.isEmpty { aliasText = trans }
        let picRaw = ncmStr(row["picUrl"]).isEmpty
            ? (ncmStr(row["img1v1Url"]).isEmpty ? ncmStr(row["cover"]) : ncmStr(row["img1v1Url"]))
            : ncmStr(row["picUrl"])
        let pic = ncmHTTPS(picRaw)
        let fans = max(ncmInt(row["fansCount"]), max(ncmInt(row["fans"]), max(ncmInt(row["fansCnt"]), max(ncmInt(row["followers"]), ncmInt(row["followerCount"])))))
        let online = max(ncmInt(row["onlineCount"]), max(ncmInt(row["listenerCount"]), ncmInt(row["todayListen"])))
        return NeteaseArtist(id: id, name: name, alias: aliasText, pic: pic,
                             fansCount: fans, onlineCount: online,
                             briefDesc: ncmStr(row["briefDesc"]),
                             musicSize: ncmInt(row["musicSize"]), albumSize: ncmInt(row["albumSize"]))
    }

    private static func findFansCount(_ obj: [String: Any]) -> Int {
        for key in ["fansCnt", "fansCount", "followers", "followerCount", "fans", "fansNum"] {
            let n = ncmInt(obj[key])
            if n > 0 { return n }
        }
        if let data = obj["data"] as? [String: Any], data.count > 0 {
            return findFansCount(data)
        }
        return 0
    }

    // MARK: 搜索 / 推荐

    func search(keywords: String, limit: Int = 30, offset: Int = 0) async throws -> (songs: [NeteaseSong], total: Int) {
        let keyword = keywords.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return ([], 0) }
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/cloudsearch", [
                "keywords": keyword, "type": "1", "limit": "\(limit)", "offset": "\(offset)"
            ])
        } else {
            obj = try await post("/api/cloudsearch/pc", [
                "s": keyword, "type": 1, "limit": limit, "offset": offset, "total": true
            ])
        }
        try Self.checkCode(obj, fallback: L("搜索失败"))
        let result = obj["result"] as? [String: Any] ?? [:]
        let rows = result["songs"] as? [[String: Any]] ?? []
        let songs = rows.compactMap { Self.mapSong($0) }
        let total = max(ncmInt(result["songCount"]), songs.count)
        return (songs, total)
    }

    func searchArtists(keywords: String, limit: Int = 30, offset: Int = 0) async throws -> (artists: [NeteaseArtist], total: Int) {
        let keyword = keywords.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return ([], 0) }
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/cloudsearch", [
                "keywords": keyword, "type": "100", "limit": "\(limit)", "offset": "\(offset)"
            ])
        } else {
            obj = try await post("/api/cloudsearch/pc", [
                "s": keyword, "type": 100, "limit": limit, "offset": offset, "total": true
            ])
        }
        try Self.checkCode(obj, fallback: L("搜索失败"))
        let result = obj["result"] as? [String: Any] ?? [:]
        var rows = result["artists"] as? [[String: Any]] ?? []
        if rows.isEmpty { rows = obj["artists"] as? [[String: Any]] ?? [] }
        let artists = rows.compactMap { Self.mapArtist($0) }
        let total = max(ncmInt(result["artistCount"]), artists.count)
        return (artists, total)
    }

    func searchPlaylists(keywords: String, limit: Int = 30, offset: Int = 0) async throws -> (playlists: [NeteasePlaylist], total: Int) {
        let keyword = keywords.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return ([], 0) }
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/cloudsearch", ["keywords": keyword, "type": "1000", "limit": "\(limit)", "offset": "\(offset)"])
        } else {
            obj = try await post("/api/cloudsearch/pc", ["s": keyword, "type": 1000, "limit": limit, "offset": offset, "total": true])
        }
        try Self.checkCode(obj, fallback: L("搜索失败"))
        let result = obj["result"] as? [String: Any] ?? [:]
        let rows = result["playlists"] as? [[String: Any]] ?? []
        var out: [NeteasePlaylist] = []
        for row in rows {
            let id = ncmStr(row["id"])
            let name = ncmStr(row["name"])
            guard !id.isEmpty, !name.isEmpty else { continue }
            let coverRaw = ncmStr(row["coverImgUrl"]).isEmpty ? ncmStr(row["picUrl"]) : ncmStr(row["coverImgUrl"])
            let creatorObj = row["creator"] as? [String: Any] ?? [:]
            let creator = ncmStr(creatorObj["nickname"]).isEmpty ? ncmStr(row["creatorName"]) : ncmStr(creatorObj["nickname"])
            out.append(NeteasePlaylist(id: id, name: name, cover: ncmHTTPS(coverRaw),
                                       trackCount: ncmInt(row["trackCount"]), creator: creator,
                                       playCount: ncmInt(row["playCount"])))
        }
        let total = max(ncmInt(result["playlistCount"]), out.count)
        return (out, total)
    }

    func searchAlbums(keywords: String, limit: Int = 30, offset: Int = 0) async throws -> (albums: [NeteaseAlbum], total: Int) {
        let keyword = keywords.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return ([], 0) }
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/cloudsearch", ["keywords": keyword, "type": "10", "limit": "\(limit)", "offset": "\(offset)"])
        } else {
            obj = try await post("/api/cloudsearch/pc", ["s": keyword, "type": 10, "limit": limit, "offset": offset, "total": true])
        }
        try Self.checkCode(obj, fallback: L("搜索失败"))
        let result = obj["result"] as? [String: Any] ?? [:]
        let rows = result["albums"] as? [[String: Any]] ?? []
        var out: [NeteaseAlbum] = []
        for row in rows {
            let id = ncmStr(row["id"])
            let name = ncmStr(row["name"])
            guard !id.isEmpty, !name.isEmpty else { continue }
            let artists = row["artists"] as? [[String: Any]] ?? []
            let artist = artists.compactMap { ncmStr($0["name"]) }.filter { !$0.isEmpty }.joined(separator: " / ")
            let pic = ncmHTTPS(ncmStr(row["picUrl"]).isEmpty ? ncmStr(row["blurPicUrl"]) : ncmStr(row["picUrl"]))
            out.append(NeteaseAlbum(id: id, name: name, pic: pic, artist: artist,
                                    songCount: max(ncmInt(row["size"]), ncmInt(row["songCount"]))))
        }
        let total = max(ncmInt(result["albumCount"]), out.count)
        return (out, total)
    }

    func searchMVs(keywords: String, limit: Int = 30, offset: Int = 0) async throws -> (mvs: [NeteaseMV], total: Int) {
        let keyword = keywords.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return ([], 0) }
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/cloudsearch", ["keywords": keyword, "type": "1004", "limit": "\(limit)", "offset": "\(offset)"])
        } else {
            obj = try await post("/api/cloudsearch/pc", ["s": keyword, "type": 1004, "limit": limit, "offset": offset, "total": true])
        }
        try Self.checkCode(obj, fallback: L("搜索失败"))
        let result = obj["result"] as? [String: Any] ?? [:]
        let rows = result["mvs"] as? [[String: Any]] ?? []
        var out: [NeteaseMV] = []
        for row in rows {
            let id = ncmStr(row["id"])
            let name = ncmStr(row["name"])
            guard !id.isEmpty, !name.isEmpty else { continue }
            let artists = row["artists"] as? [[String: Any]] ?? []
            var artist = artists.compactMap { ncmStr($0["name"]) }.filter { !$0.isEmpty }.joined(separator: " / ")
            if artist.isEmpty { artist = ncmStr(row["artistName"]) }
            let pic = ncmHTTPS(ncmStr(row["cover"]).isEmpty ? ncmStr(row["picUrl"]) : ncmStr(row["cover"]))
            out.append(NeteaseMV(id: id, name: name, pic: pic, artist: artist,
                                 playCount: ncmInt(row["playCount"]),
                                 duration: ncmInt(row["duration"])))
        }
        let total = max(ncmInt(result["mvCount"]), out.count)
        return (out, total)
    }

    func albumDetail(id: String) async throws -> (album: NeteaseAlbum, songs: [NeteaseSong]) {
        let albumId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !albumId.isEmpty else {
            throw AnimeError.message(L("获取专辑详情失败"))
        }
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/album", ["id": albumId])
        } else {
            obj = try await post("/api/v1/album/\(albumId)", [:])
        }
        try Self.checkCode(obj, fallback: L("获取专辑详情失败"))
        let rows = obj["songs"] as? [[String: Any]] ?? []
        let songs = rows.compactMap { Self.mapSong($0) }
        let alb = obj["album"] as? [String: Any] ?? [:]
        let artists = alb["artists"] as? [[String: Any]] ?? []
        let artistName = artists.compactMap { ncmStr($0["name"]) }.filter { !$0.isEmpty }.joined(separator: " / ")
        let albumName = ncmStr(alb["name"])
        let picRaw = ncmStr(alb["picUrl"]).isEmpty ? ncmStr(alb["blurPicUrl"]) : ncmStr(alb["picUrl"])
        let album = NeteaseAlbum(id: albumId,
                                 name: albumName.isEmpty ? albumId : albumName,
                                 pic: ncmHTTPS(picRaw),
                                 artist: artistName,
                                 songCount: max(ncmInt(alb["size"]), songs.count))
        return (album, songs)
    }

    private static func extractMVURL(_ obj: [String: Any]) -> String {
        let data = obj["data"] as? [String: Any] ?? obj
        var url = ncmStr(data["url"])
        if url.isEmpty, let nested = data["data"] as? [String: Any] {
            url = ncmStr(nested["url"])
        }
        if url.isEmpty, let brs = data["brs"] as? [String: Any] {
            for key in ["1080", "720", "480", "240"] {
                if let item = brs[key] as? [String: Any], !ncmStr(item["url"]).isEmpty {
                    url = ncmStr(item["url"])
                    break
                }
            }
        }
        return ncmHTTPS(url)
    }

    func mvURL(id: String) async throws -> String {
        let mvId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !mvId.isEmpty else { throw AnimeError.message(L("获取播放地址失败")) }
        let numericId: Any = Int(mvId) ?? mvId
        if !activeRemoteBase.isEmpty {
            let obj = try await remoteCall("/mv/url", ["id": mvId, "r": "1080"])
            try Self.checkCode(obj, fallback: L("获取播放地址失败"))
            let url = Self.extractMVURL(obj)
            if !url.isEmpty { return url }
        }
        // 1) eapi 接口（部分账号/地区可用）
        do {
            let obj = try await post("/api/mv/url", ["id": numericId, "r": 1080])
            if ncmInt(obj["code"]) == 200 || obj["data"] != nil {
                let url = Self.extractMVURL(obj)
                if !url.isEmpty { return url }
            }
        } catch {}
        // 2) weapi 接口（MV 地址主要走 weapi）
        for r in [1080, 720, 480, 240] {
            do {
                let obj = try await weapiPost("/api/mv/url", ["id": numericId, "r": r])
                if ncmInt(obj["code"]) == 200 || obj["data"] != nil {
                    let url = Self.extractMVURL(obj)
                    if !url.isEmpty { return url }
                }
            } catch { continue }
        }
        throw AnimeError.message(L("获取播放地址失败"))
    }

    func artistDetail(id: String) async throws -> NeteaseArtist? {
        let artistId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !artistId.isEmpty else { return nil }
        let numericId: Any = Int(artistId) ?? artistId
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/artist/head/info/get", ["id": artistId])
        } else {
            obj = try await post("/api/artist/head/info/get", ["id": numericId])
        }
        try Self.checkCode(obj, fallback: L("获取歌手详情失败"))
        let data = obj["data"] as? [String: Any] ?? obj
        let row = data["artist"] as? [String: Any] ?? data
        guard var artist = Self.mapArtist(row) else { return nil }
        if artist.pic.isEmpty, let user = data["user"] as? [String: Any] {
            artist.pic = ncmHTTPS(ncmStr(user["avatarUrl"]))
        }
        if artist.alias.isEmpty, let transNames = row["transNames"] as? [String] {
            artist.alias = transNames.map { ncmStr($0) }.filter { !$0.isEmpty }.joined(separator: " / ")
        }
        if artist.briefDesc.isEmpty {
            artist.briefDesc = ncmStr(data["briefDesc"])
        }
        // 粉丝数量（兼容新旧接口路径与字段名）
        if artist.fansCount <= 0 {
            let followPaths = ["/artist/follow/count/get", "/artist/follow/count"]
            for path in followPaths {
                do {
                    let followObj: [String: Any]
                    if !activeRemoteBase.isEmpty {
                        followObj = try await remoteCall(path, ["id": artistId])
                    } else {
                        followObj = try await post("/api" + path, ["id": numericId])
                    }
                    let fans = Self.findFansCount(followObj)
                    if fans > 0 {
                        artist.fansCount = fans
                        if let fdata = followObj["data"] as? [String: Any] {
                            let online = max(ncmInt(fdata["onlineCount"]), ncmInt(fdata["listenerCount"]))
                            if online > 0 { artist.onlineCount = online }
                        }
                        break
                    }
                } catch {
                    continue
                }
            }
        }
        return artist
    }

    func artistHotSongs(id: String, limit: Int = 50) async throws -> [NeteaseSong] {
        let artistId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !artistId.isEmpty else { return [] }
        let numericId: Any = Int(artistId) ?? artistId
        if !activeRemoteBase.isEmpty {
            let obj = try await remoteCall("/artist/top/song", ["id": artistId])
            var rows = obj["songs"] as? [[String: Any]] ?? []
            if rows.isEmpty { rows = obj["hotSongs"] as? [[String: Any]] ?? [] }
            return rows.compactMap { Self.mapSong($0) }
        }
        do {
            let obj = try await post("/api/artist/top/song", ["id": numericId])
            var rows = obj["songs"] as? [[String: Any]] ?? []
            if rows.isEmpty { rows = obj["hotSongs"] as? [[String: Any]] ?? [] }
            if !rows.isEmpty { return rows.compactMap { Self.mapSong($0) } }
        } catch {}
        let obj = try await post("/api/v2/artist/songs", ["id": numericId, "limit": limit, "offset": 0])
        try Self.checkCode(obj, fallback: L("获取歌手歌曲失败"))
        let rows = obj["songs"] as? [[String: Any]] ?? []
        return rows.compactMap { Self.mapSong($0) }
    }

    func recommendSongs(limit: Int = 20) async throws -> [NeteaseSong] {
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/personalized/newsong", ["limit": "\(limit)", "timestamp": "\(Int(Date().timeIntervalSince1970))"])
        } else {
            obj = try await post("/api/personalized/newsong", [
                "type": "recommend",
                "limit": limit,
                "areaId": 0,
                "timestamp": Int(Date().timeIntervalSince1970)
            ])
        }
        try Self.checkCode(obj, fallback: L("获取推荐失败"))
        let rows = obj["result"] as? [[String: Any]] ?? []
        var out: [NeteaseSong] = []
        for row in rows {
            if let song = row["song"] as? [String: Any],
               let item = Self.mapSong(song, fallbackId: ncmStr(row["id"])) {
                out.append(item)
            } else if let item = Self.mapSong(row) {
                out.append(item)
            }
        }
        return out
    }

    // MARK: 歌单

    func recommendPlaylists(limit: Int = 12) async throws -> [NeteasePlaylist] {
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/personalized", ["limit": "\(limit)"])
        } else {
            obj = try await post("/api/personalized/playlist", [
                "limit": limit,
                "total": true,
                "n": 1000,
                "timestamp": Int(Date().timeIntervalSince1970)
            ])
        }
        try Self.checkCode(obj, fallback: L("获取推荐歌单失败"))
        let rows = obj["result"] as? [[String: Any]] ?? []
        var out: [NeteasePlaylist] = []
        for row in rows {
            let id = ncmStr(row["id"])
            let name = ncmStr(row["name"])
            guard !id.isEmpty, !name.isEmpty else { continue }
            let cover = ncmStr(row["picUrl"]).isEmpty ? ncmStr(row["coverImgUrl"]) : ncmStr(row["picUrl"])
            let creator = ncmStr((row["creator"] as? [String: Any])?["nickname"])
            out.append(NeteasePlaylist(id: id, name: name, cover: cover, trackCount: ncmInt(row["trackCount"]), creator: creator))
        }
        return out
    }

    func userPlaylists(userId: String) async throws -> [NeteasePlaylist] {
        guard !userId.isEmpty else { return [] }
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/user/playlist", ["uid": userId, "limit": "50", "offset": "0"])
        } else {
            obj = try await post("/api/user/playlist", ["uid": userId, "limit": 50, "offset": 0, "includeVideo": true])
        }
        try Self.checkCode(obj, fallback: L("获取歌单失败"))
        let rows = obj["playlist"] as? [[String: Any]] ?? []
        return rows.compactMap { row in
            let id = ncmStr(row["id"])
            guard !id.isEmpty else { return nil }
            let creator = row["creator"] as? [String: Any] ?? [:]
            return NeteasePlaylist(id: id,
                                   name: ncmStr(row["name"]),
                                   cover: ncmHTTPS(ncmStr(row["coverImgUrl"])),
                                   trackCount: ncmInt(row["trackCount"]),
                                   creator: ncmStr(creator["nickname"]))
        }
    }

    func playlistSongs(id: String) async throws -> (name: String, songs: [NeteaseSong], playCount: Int, creator: String, creatorAvatar: String) {
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/playlist/detail", ["id": id])
        } else {
            obj = try await post("/api/v6/playlist/detail", ["id": id, "n": 1000, "s": 8])
        }
        try Self.checkCode(obj, fallback: L("获取歌单详情失败"))
        let playlist = obj["playlist"] as? [String: Any] ?? [:]
        let tracks = playlist["tracks"] as? [[String: Any]] ?? []
        let creator = playlist["creator"] as? [String: Any] ?? [:]
        return (ncmStr(playlist["name"]),
                tracks.compactMap { Self.mapSong($0) },
                ncmInt(playlist["playCount"]),
                ncmStr(creator["nickname"]),
                ncmHTTPS(ncmStr(creator["avatarUrl"])))
    }

    func sendComment(songId: String, content: String, replyCommentId: String? = nil) async throws {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AnimeError.message(L("评论内容不能为空")) }
        guard cookies["MUSIC_U"] != nil || !activeRemoteBase.isEmpty else {
            throw AnimeError.message(L("请先在后台配置网易云 Cookie"))
        }
        let obj: [String: Any]
        if let replyId = replyCommentId, !replyId.isEmpty {
            if !activeRemoteBase.isEmpty {
                obj = try await remoteCall("/comment/reply", ["id": songId, "cid": replyId, "content": text, "type": "0"])
            } else {
                obj = try await post("/api/v1/resource/comments/reply", [
                    "threadId": "R_SO_4_\(songId)",
                    "commentId": replyId,
                    "content": text,
                    "resourceType": "0"
                ])
            }
        } else {
            if !activeRemoteBase.isEmpty {
                obj = try await remoteCall("/comment/add", ["id": songId, "content": text, "type": "0"])
            } else {
                obj = try await post("/api/resource/comments/add", [
                    "threadId": "R_SO_4_\(songId)",
                    "content": text,
                    "resourceType": "0",
                    "expressionPicId": "-1",
                    "bubbleId": "-1"
                ])
            }
        }
        try Self.checkCode(obj, fallback: L("评论发送失败"))
    }

    // MARK: 播放地址 / 歌词 / 评论

    func songURL(songId: String, level: String? = nil) async throws -> String {
        let chosen = level ?? (isLoggedIn ? "exhigh" : "standard")
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/song/url/v1", ["id": songId, "level": chosen])
        } else {
            obj = try await post("/api/song/enhance/player/url/v1", [
                "ids": "[\(songId)]",
                "level": chosen,
                "encodeType": "flac"
            ])
        }
        try Self.checkCode(obj, fallback: L("获取播放地址失败"))
        let rows = obj["data"] as? [[String: Any]] ?? []
        guard let first = rows.first else { throw AnimeError.message(L("网易云未返回播放地址")) }
        let url = ncmStr(first["url"])
        if url.isEmpty {
            if ncmInt(first["fee"]) == 1 {
                throw AnimeError.message(L("该歌曲需要网易云会员或已下架，可登录会员账号后重试"))
            }
            throw AnimeError.message(L("该歌曲暂无版权或需要登录网易云账号"))
        }
        return url
    }

    func lyrics(songId: String) async throws -> [MusicLyricLine] {
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/lyric", ["id": songId])
        } else {
            obj = try await post("/api/song/lyric", ["id": songId, "lv": 1, "kv": 1, "tv": -1])
        }
        try Self.checkCode(obj, fallback: L("获取歌词失败"))
        let lrc = obj["lrc"] as? [String: Any] ?? [:]
        let raw = ncmStr(lrc["lyric"])
        return Self.parseLRC(raw)
    }

    static func parseLRC(_ raw: String) -> [MusicLyricLine] {
        guard !raw.isEmpty else { return [] }
        let regex = try? NSRegularExpression(pattern: "\\[(\\d{1,3}):(\\d{1,2}(?:\\.\\d{1,3})?)\\]")
        var lines: [MusicLyricLine] = []
        for row in raw.components(separatedBy: .newlines) {
            let line = row.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let ns = line as NSString
            let matches = regex?.matches(in: line, range: NSRange(location: 0, length: ns.length)) ?? []
            guard !matches.isEmpty else { continue }
            var text = line
            if let last = matches.last {
                let end = last.range.location + last.range.length
                if end < ns.length { text = ns.substring(from: end) } else { text = "" }
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }
            for m in matches where m.numberOfRanges >= 3 {
                let minutes = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: m.range(at: 2))) ?? 0
                lines.append(MusicLyricLine(time: minutes * 60 + seconds, text: text))
            }
        }
        return lines.sorted { $0.time < $1.time }
    }

    func comments(songId: String, limit: Int = 30, offset: Int = 0) async throws -> [NeteaseComment] {
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/comment/music", ["id": songId, "limit": "\(limit)", "offset": "\(offset)"])
        } else {
            obj = try await post("/api/v1/resource/comments/R_SO_4_\(songId)", [
                "rid": songId, "limit": limit, "offset": offset, "beforeTime": 0
            ])
        }
        try Self.checkCode(obj, fallback: L("获取评论失败"))
        func parse(_ rows: [[String: Any]], hot: Bool) -> [NeteaseComment] {
            rows.compactMap { row in
                let content = ncmStr(row["content"])
                guard !content.isEmpty else { return nil }
                let user = row["user"] as? [String: Any] ?? [:]
                let id = ncmStr(row["commentId"]).isEmpty ? ncmStr(row["id"]) : ncmStr(row["commentId"])
                let timeMs = ncmInt(row["time"])
                return NeteaseComment(id: id.isEmpty ? UUID().uuidString : id,
                                      nickname: ncmStr(user["nickname"]).isEmpty ? L("网易云用户") : ncmStr(user["nickname"]),
                                      avatar: ncmHTTPS(ncmStr(user["avatarUrl"])),
                                      content: content,
                                      time: Double(timeMs) / 1000.0,
                                      likedCount: ncmInt(row["likedCount"]),
                                      isHot: hot)
            }
        }
        let hot = parse(obj["hotComments"] as? [[String: Any]] ?? [], hot: true)
        let latest = parse(obj["comments"] as? [[String: Any]] ?? [], hot: false)
        var seen = Set<String>()
        return (hot + latest).filter { seen.insert($0.id).inserted }
    }

    // MARK: 登录

    func loginCellphone(phone: String, password: String) async throws {
        let trimmedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPhone.isEmpty, !password.isEmpty else {
            throw AnimeError.message(L("请输入手机号和密码"))
        }
        DispatchQueue.main.async { [weak self] in self?.pendingVerifyURL = nil }
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/login/cellphone", ["phone": trimmedPhone, "password": password])
        } else {
            obj = try await weapiPost("/api/w/login/cellphone", [
                "type": "1",
                "https": "true",
                "phone": trimmedPhone,
                "countrycode": "86",
                "password": AnimeCrypto.md5Hex(password),
                "remember": "true",
                "secureCaptcha": ""
            ])
        }
        if ncmInt(obj["code"]) == -462 {
            captureVerifyURL(obj)
            throw AnimeError.message(L("网易云触发安全验证，请改用验证码登录或稍后重试"))
        }
        try Self.checkCode(obj, fallback: L("登录失败"))
        DispatchQueue.main.async { [weak self] in self?.pendingVerifyURL = nil }
        guard cookies["MUSIC_U"] != nil else {
            throw AnimeError.message(L("登录成功但未收到 MUSIC_U Cookie，请尝试扫码登录"))
        }
        if let p = obj["profile"] as? [String: Any] {
            let data = NeteaseProfile(userId: ncmStr(p["userId"]),
                                      nickname: ncmStr(p["nickname"]),
                                      avatarUrl: ncmHTTPS(ncmStr(p["avatarUrl"])))
            saveProfile(data)
        } else {
            await refreshProfile()
        }
    }

    /// 发送短信验证码（验证码登录）
    func sendCaptcha(phone: String) async throws {
        let trimmedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPhone.isEmpty else { throw AnimeError.message(L("请输入手机号")) }
        let base: [String: Any] = [
            "ctcode": "86",
            "secrete": "music_middleuser_pclogin",
            "cellphone": trimmedPhone
        ]
        if !activeRemoteBase.isEmpty {
            let obj = try await remoteCall("/captcha/sent", ["phone": trimmedPhone])
            try Self.checkCode(obj, fallback: L("验证码发送失败"))
            return
        }
        do {
            let obj = try await weapiPost("/api/sms/captcha/sent", base)
            try Self.checkCode(obj, fallback: L("验证码发送失败"))
        } catch {
            let primaryError = error
            // eapi 新版接口兜底
            do {
                let obj = try await post("/api/middle/captcha/sent/v1", base.merging(["scene": "0"]) { _, new in new })
                try Self.checkCode(obj, fallback: L("验证码发送失败"))
            } catch {
                throw primaryError
            }
        }
    }

    /// 手机号 + 短信验证码登录
    func loginCellphoneCaptcha(phone: String, captcha: String) async throws {
        let trimmedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCode = captcha.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPhone.isEmpty else { throw AnimeError.message(L("请输入手机号")) }
        guard !trimmedCode.isEmpty else { throw AnimeError.message(L("请输入短信验证码")) }
        DispatchQueue.main.async { [weak self] in self?.pendingVerifyURL = nil }
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/login/cellphone", ["phone": trimmedPhone, "captcha": trimmedCode])
        } else {
            obj = try await weapiPost("/api/w/login/cellphone", [
                "type": "1",
                "https": "true",
                "phone": trimmedPhone,
                "countrycode": "86",
                "captcha": trimmedCode,
                "remember": "true",
                "secureCaptcha": ""
            ])
        }
        if ncmInt(obj["code"]) == -462 {
            captureVerifyURL(obj)
            let block = ((obj["data"] as? [String: Any])?["blockText"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw AnimeError.message(block.isEmpty ? L("网易云触发安全验证，请稍后重试或更换网络") : block)
        }
        try Self.checkCode(obj, fallback: L("验证码登录失败"))
        DispatchQueue.main.async { [weak self] in self?.pendingVerifyURL = nil }
        guard cookies["MUSIC_U"] != nil else {
            throw AnimeError.message(L("登录成功但未收到 MUSIC_U Cookie，请尝试扫码登录"))
        }
        if let p = obj["profile"] as? [String: Any] {
            let data = NeteaseProfile(userId: ncmStr(p["userId"]),
                                      nickname: ncmStr(p["nickname"]),
                                      avatarUrl: ncmHTTPS(ncmStr(p["avatarUrl"])))
            saveProfile(data)
        } else {
            await refreshProfile()
        }
    }

    func qrKey() async throws -> String {
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/login/qr/key", ["type": "3"])
        } else {
            obj = try await post("/api/login/qrcode/unikey", ["type": 3])
        }
        try Self.checkCode(obj, fallback: L("获取登录二维码失败"))
        var key = ncmStr(obj["unikey"])
        if key.isEmpty, let data = obj["data"] as? [String: Any] {
            key = ncmStr(data["unikey"])
            if key.isEmpty, let inner = data["data"] as? [String: Any] {
                key = ncmStr(inner["unikey"])
            }
        }
        guard !key.isEmpty else { throw AnimeError.message(L("未获取到二维码 key")) }
        return key
    }

    func qrCheck(key: String) async throws -> (code: Int, message: String) {
        let obj: [String: Any]
        if !activeRemoteBase.isEmpty {
            obj = try await remoteCall("/login/qr/check", ["key": key, "type": "3"])
        } else {
            obj = try await post("/api/login/qrcode/client/login", ["key": key, "type": 3])
        }
        let code = ncmInt(obj["code"])
        var message = ncmStr(obj["message"]).isEmpty ? ncmStr(obj["msg"]) : ncmStr(obj["message"])
        if code == -462 && message.isEmpty {
            message = ((obj["data"] as? [String: Any])?["blockText"] as? String) ?? "触发安全验证"
        }
        if code == 803 {
            await refreshProfile()
        }
        return (code, message)
    }

    /// 直接使用浏览器/其他客户端获取的 Cookie 登录（至少包含 MUSIC_U）
    func loginWithCookie(_ raw: String) async throws {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = cleaned.range(of: "cookie:", options: [.caseInsensitive]) {
            cleaned = String(cleaned[range.upperBound...])
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.contains("MUSIC_U=") else {
            throw AnimeError.message(L("Cookie 中缺少 MUSIC_U"))
        }
        var parsed: [String: String] = [:]
        let normalized = cleaned.replacingOccurrences(of: "\r", with: ";").replacingOccurrences(of: "\n", with: ";")
        for pair in normalized.split(separator: ";") {
            let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty {
                parsed[parts[0]] = parts[1]
            }
        }
        guard let musicU = parsed["MUSIC_U"], !musicU.isEmpty else {
            throw AnimeError.message(L("Cookie 中缺少 MUSIC_U"))
        }
        for (k, v) in parsed { cookies[k] = v }
        persistCookies()
        DispatchQueue.main.async { [weak self] in
            self?.pendingVerifyURL = nil
            self?.isLoggedIn = true
        }
        let ok = await refreshProfile()
        if !ok {
            cookies.removeValue(forKey: "MUSIC_U")
            cookies.removeValue(forKey: "MUSIC_A")
            persistCookies()
            DispatchQueue.main.async { [weak self] in
                self?.isLoggedIn = false
                self?.profile = nil
            }
            throw AnimeError.message(L("Cookie 无效或已过期，请重新获取 MUSIC_U"))
        }
    }

    @discardableResult
    func refreshProfile() async -> Bool {
        guard cookies["MUSIC_U"] != nil else {
            await MainActor.run { [weak self] in
                self?.profile = nil
                self?.isLoggedIn = false
            }
            return false
        }
        do {
            let obj: [String: Any]
            if !activeRemoteBase.isEmpty {
                obj = try await remoteCall("/user/account")
            } else {
                obj = try await post("/api/w/nuser/account/get", [:])
            }
            if let p = obj["profile"] as? [String: Any], !ncmStr(p["userId"]).isEmpty {
                let data = NeteaseProfile(userId: ncmStr(p["userId"]),
                                          nickname: ncmStr(p["nickname"]).isEmpty ? L("网易云用户") : ncmStr(p["nickname"]),
                                          avatarUrl: ncmHTTPS(ncmStr(p["avatarUrl"])))
                await MainActor.run { [weak self] in
                    self?.profile = data
                    self?.isLoggedIn = true
                    self?.persistProfile()
                }
                return true
            } else {
                await MainActor.run { [weak self] in
                    self?.profile = nil
                    self?.isLoggedIn = false
                }
                return false
            }
        } catch {
            // 保持本地缓存的登录态，网络恢复后重试
            return await MainActor.run { [weak self] in self?.profile != nil }
        }
    }

    private func saveProfile(_ data: NeteaseProfile) {
        DispatchQueue.main.async { [weak self] in
            self?.profile = data
            self?.isLoggedIn = true
            self?.persistProfile()
        }
    }

    func logout() async {
        if !activeRemoteBase.isEmpty {
            _ = try? await remoteCall("/logout")
        } else {
            _ = try? await post("/api/logout", [:])
        }
        cookies.removeAll()
        persistCookies()
        defaults.removeObject(forKey: Self.profileKey)
        DispatchQueue.main.async { [weak self] in
            self?.profile = nil
            self?.isLoggedIn = false
        }
    }

    // MARK: 二维码图片

    static func qrImage(from text: String, size: CGFloat = 240) -> UIImage? {
        guard let data = text.data(using: .utf8), let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let extent = output.extent
        let scale = size / max(extent.width, extent.height)
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - 音乐源辅助

enum BuiltinNetease {
    static var isLoggedIn: Bool { NeteaseSession.shared.isLoggedIn }
}
