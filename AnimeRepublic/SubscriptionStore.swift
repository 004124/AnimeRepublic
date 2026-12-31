import Foundation
import SwiftUI

// MARK: - URL 编码（兼容中文 / emoji 路径与规则文件名）

enum AnimeURL {
    private static let allowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.insert(charactersIn: "#[]@:/?&=+;,!$'()*~%")
        return set
    }()

    /// 把中文、emoji、空格等非 ASCII / 非法字符做 UTF-8 百分号编码，保留 URL 结构与已有的 %XX。
    static func encode(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return value }
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    /// 优先直接解析；失败时先编码再解析（iOS 16 的 URL(string:) 遇到未编码中文 / emoji 会返回 nil）。
    static func make(_ raw: String) -> URL? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if let url = URL(string: value), url.scheme != nil { return url }
        let encoded = encode(value)
        if let url = URL(string: encoded) { return url }
        return URL(string: value)
    }

    static func fileStem(_ url: URL) -> String {
        let component = url.lastPathComponent
        let decoded = component.removingPercentEncoding ?? component
        let stem = (decoded as NSString).deletingPathExtension
        return stem.isEmpty ? decoded : stem
    }
}

// MARK: - TVBox 订阅模型

struct TVBoxSite: Codable, Hashable, Identifiable {
    var id: String { key.isEmpty ? name : key }
    let key: String
    let name: String
    let type: Int?
    let api: String
    let ext: String
    let searchable: Bool
    var player: String? = nil

    /// 后台指定的播放器类型：auto / music / video
    var playerMode: String {
        let p = (player ?? "auto").lowercased()
        return (p == "music" || p == "video") ? p : "auto"
    }

    /// 类型标签：JS / PY / JAR / JSON / API / 本地
    var kindLabel: String {
        let lower = api.lowercased()
        let urlPath = (URL(string: api)?.path ?? "").lowercased()
        if urlPath.hasSuffix(".js") || lower.hasSuffix(".js") || lower.contains(".js?") { return "JS" }
        if urlPath.hasSuffix(".py") || lower.hasSuffix(".py") || lower.contains(".py?") { return "PY" }
        if urlPath.hasSuffix(".jar") || lower.hasSuffix(".jar") || lower.contains(".jar?") || lower.hasPrefix("csp_") { return "JAR" }
        if urlPath.hasSuffix(".json") || lower.hasSuffix(".json") || lower.contains(".json?") { return "JSON" }
        if lower.hasPrefix("http") { return "API" }
        if lower.hasPrefix("builtin://") { return "BUILTIN" }
        return "本地"
    }

    var isBuiltin: Bool { api.hasPrefix("builtin://") }

    var isBaxlan: Bool { api == "builtin://baxlan" }

    var isZoklan: Bool { api == "builtin://zoklan" }

    var isBasbas: Bool { api == "builtin://basbas" }

    var isHanxiaoquan: Bool { api == "builtin://hanxiaoquan" }

    var isWangwang: Bool { api == "builtin://wangwang" }

    var isHanju: Bool { api == "builtin://hanju" }

    var isKoznak: Bool { api == "builtin://koznak" }

    var isSinzar: Bool { api == "builtin://sinzar" }

    var isKugou: Bool { api == "builtin://kugou" }

    /// 是否能按通用 CMS JSON 接口直接请求
    var isGenericPlayable: Bool {
        if isBuiltin { return false }
        let lower = api.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return false }
        if lower.hasSuffix(".js") || lower.contains(".js?") { return false }
        if lower.hasSuffix(".py") || lower.contains(".py?") { return false }
        if lower.hasSuffix(".jar") || lower.contains(".jar?") { return false }
        return true
    }

    var extPreview: String {
        let v = ext.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty { return "—" }
        if v.count > 42 { return String(v.prefix(42)) + "…" }
        return v
    }
}

struct TVBoxLive: Codable, Hashable, Identifiable {
    var id: String { "\(name)|\(url)" }
    let name: String
    let url: String
    let group: String
    let ua: String
    let logo: String
}

struct TVBoxParse: Codable, Hashable, Identifiable {
    var id: String { "\(name)|\(url)" }
    let name: String
    let url: String
    let type: Int?
}

struct TVBoxSubscription: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var url: String
    var builtin: Bool
    var updatedAt: Double
    var sites: [TVBoxSite]
    var lives: [TVBoxLive]
    var parses: [TVBoxParse]
    var spider: String? = nil

    static let builtinID = "builtin-comic-city"
    static let builtinSiteKey = "comiccity"

    /// 内置 Sinzar drpy JS 规则源码（Resources/sinzar.js）
    static let sinzarRuleSource: String = {
        if let path = Bundle.main.path(forResource: "sinzar", ofType: "js"),
           let src = try? String(contentsOfFile: path, encoding: .utf8) {
            return src
        }
        return ""
    }()

    /// 内置酷狗音乐 drpy2 JS 规则源码（Resources/kugou.js）
    static let kugouRuleSource: String = {
        if let path = Bundle.main.path(forResource: "kugou", ofType: "js"),
           let src = try? String(contentsOfFile: path, encoding: .utf8) {
            return src
        }
        return ""
    }()

    static var builtin: TVBoxSubscription {
        TVBoxSubscription(id: builtinID,
                          name: "Greasy TV 内置源",
                          url: "",
                          builtin: true,
                          updatedAt: 0,
                          sites: [TVBoxSite(key: builtinSiteKey, name: "Greasy TV 动漫", type: nil,
                                            api: "builtin://comic-city", ext: "", searchable: true),
                                  TVBoxSite(key: "baxlan", name: "Baxlan 影视", type: nil,
                                            api: "builtin://baxlan", ext: "", searchable: true),
                                  TVBoxSite(key: "zoklan", name: "Zoklan 影视", type: nil,
                                            api: "builtin://zoklan", ext: "", searchable: true),
                                  TVBoxSite(key: "basbas", name: "Basbas 影视", type: nil,
                                            api: "builtin://basbas", ext: "", searchable: true),
                                  TVBoxSite(key: "hanxiaoquan", name: "酷我音乐", type: nil,
                                            api: "builtin://hanxiaoquan", ext: "", searchable: true),
                                  TVBoxSite(key: "kugou", name: "酷狗音乐", type: 2,
                                            api: "builtin://kugou", ext: kugouRuleSource, searchable: true),
                                  TVBoxSite(key: "wangwang", name: "旺旺影视", type: nil,
                                            api: "builtin://wangwang", ext: "", searchable: true),
                                  TVBoxSite(key: "koznak", name: "Koznak", type: nil,
                                            api: "builtin://koznak", ext: "", searchable: true),
                                  TVBoxSite(key: "sinzar", name: "Sinzar 影视", type: 2,
                                            api: "builtin://sinzar", ext: sinzarRuleSource, searchable: true)],
                          lives: [],
                          parses: [])
    }
}

/// 独立直播订阅（m3u / m3u8 / txt）
struct LiveSubscription: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var url: String
    var channelCount: Int
    var updatedAt: Double
}

struct RemoteBuiltinOverride: Codable, Equatable {
    var mode: String
    var name: String
    var api: String
    var ext: String
    var type: Int
    var searchable: Bool
}

private let officialNoticeMarker = "\u{200B}\u{200C}\u{200D}"
private let sinzarMetaSourceKey = "sinzar_meta_sync"
private let giftCardSourceKey = "gift_cards_sync"
private let liveSourceKey = "live_sources_sync"
private let vipConfiguredMarker = "__vip_configured__"
private let sourcesConfiguredMarker = "__sources_configured__"
private let deletedUserNameMarker = "__deleted_user__"
private let vipUntilPrefix = "__vip_until__="
private let longTermGrantsMarker = "__long_term_grants__"
private let copyMovieOffMarker = "perm_copy_movie_link_off"

struct RemoteGiftCard: Codable, Equatable, Hashable, Identifiable {
    var code: String
    var days: Int
    var expiresAt: String?
    var note: String?
    var id: String { code }
}

struct RemoteLiveSource: Codable, Equatable, Hashable, Identifiable {
    var id: String
    var name: String
    var url: String
    var group: String?
    var logo: String?
    var sort: Int?
    var enabled: Bool?
    var visibleDefault: Bool?
    var visibleVIP: Bool?
    var note: String?
    var createdAt: String?
    var updatedAt: String?
    var isEnabled: Bool { enabled ?? true }
    var isDefaultVisible: Bool { visibleDefault ?? false }
    var isVIPVisible: Bool { visibleVIP ?? false }
}

struct GiftCardRedemptionRecord: Codable, Equatable, Identifiable {
    var id: String { "\(code)_\(redeemedAt)" }
    var code: String
    var redeemedAt: String
    var days: Int
    var beforeExpiry: String?
    var afterExpiry: String
}

private func remoteBoolValue(_ raw: [String: Any], keys: [String]) -> Bool {
    for key in keys {
        if let b = raw[key] as? Bool { return b }
        if let n = raw[key] as? NSNumber { return n.boolValue }
        if let s = raw[key] as? String {
            let v = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if v == "1" || v == "true" || v == "yes" || v == "official" || v == "官方" { return true }
        }
    }
    return false
}

struct RemoteNotice: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var content: String
    var createdAt: String?
    var official: Bool
    var url: String
    var version: String
    var force: Bool
    var popup: Bool
    var style: String
    var icon: String
    var cancelable: Bool
    var showCancel: Bool
    var confirmText: String
    var confirmAction: String
    var confirmValue: String
    var cancelText: String
    var cancelAction: String
    var cancelValue: String
    var popupFrequency: String
    var popupPeriod: String
    var morningStart: String
    var morningEnd: String
    var eveningStart: String
    var eveningEnd: String

    init(id: String, title: String, content: String, createdAt: String?, official: Bool = false,
         url: String = "", version: String = "", force: Bool = false,
         popup: Bool = false, style: String = "classic", icon: String = "",
         cancelable: Bool = true, showCancel: Bool = true,
         confirmText: String = "确定", confirmAction: String = "none", confirmValue: String = "",
         cancelText: String = "取消", cancelAction: String = "none", cancelValue: String = "",
         popupFrequency: String = "always", popupPeriod: String = "all",
         morningStart: String = "06:00", morningEnd: String = "12:00",
         eveningStart: String = "18:00", eveningEnd: String = "23:59") {
        self.id = id
        self.title = title
        self.content = content
        self.createdAt = createdAt
        self.official = official
        self.url = url
        self.version = version
        self.force = force
        self.popup = popup
        self.style = style
        self.icon = icon
        self.cancelable = cancelable
        self.showCancel = showCancel
        self.confirmText = confirmText
        self.confirmAction = confirmAction
        self.confirmValue = confirmValue
        self.cancelText = cancelText
        self.cancelAction = cancelAction
        self.cancelValue = cancelValue
        self.popupFrequency = popupFrequency
        self.popupPeriod = popupPeriod
        self.morningStart = morningStart
        self.morningEnd = morningEnd
        self.eveningStart = eveningStart
        self.eveningEnd = eveningEnd
    }

    enum CodingKeys: String, CodingKey {
        case id, title, content, createdAt, official, url, version, force, popup, style
        case icon, cancelable, showCancel, confirmText, confirmAction, confirmValue, cancelText, cancelAction, cancelValue
        case popupFrequency, popupPeriod, morningStart, morningEnd, eveningStart, eveningEnd
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        content = try c.decodeIfPresent(String.self, forKey: .content) ?? ""
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        official = try c.decodeIfPresent(Bool.self, forKey: .official) ?? false
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? ""
        force = try c.decodeIfPresent(Bool.self, forKey: .force) ?? false
        popup = try c.decodeIfPresent(Bool.self, forKey: .popup) ?? false
        style = try c.decodeIfPresent(String.self, forKey: .style) ?? "classic"
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? ""
        cancelable = try c.decodeIfPresent(Bool.self, forKey: .cancelable) ?? true
        showCancel = try c.decodeIfPresent(Bool.self, forKey: .showCancel) ?? true
        confirmText = try c.decodeIfPresent(String.self, forKey: .confirmText) ?? "确定"
        confirmAction = try c.decodeIfPresent(String.self, forKey: .confirmAction) ?? "none"
        confirmValue = try c.decodeIfPresent(String.self, forKey: .confirmValue) ?? ""
        cancelText = try c.decodeIfPresent(String.self, forKey: .cancelText) ?? "取消"
        cancelAction = try c.decodeIfPresent(String.self, forKey: .cancelAction) ?? "none"
        cancelValue = try c.decodeIfPresent(String.self, forKey: .cancelValue) ?? ""
        popupFrequency = try c.decodeIfPresent(String.self, forKey: .popupFrequency) ?? "always"
        popupPeriod = try c.decodeIfPresent(String.self, forKey: .popupPeriod) ?? "all"
        morningStart = try c.decodeIfPresent(String.self, forKey: .morningStart) ?? "06:00"
        morningEnd = try c.decodeIfPresent(String.self, forKey: .morningEnd) ?? "12:00"
        eveningStart = try c.decodeIfPresent(String.self, forKey: .eveningStart) ?? "18:00"
        eveningEnd = try c.decodeIfPresent(String.self, forKey: .eveningEnd) ?? "23:59"
    }

    // MARK: 远程开屏页（后台通过通知 style 配置：splash_image / splash_html）

    static let splashHTMLMarker = "@@SPLASH_HTML_B64@@"

    var splashKind: String? {
        switch style.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "splash_image", "splash-image", "splashimage": return "image"
        case "splash_html", "splash-html", "splashhtml": return "html"
        default: return nil
        }
    }

    var isSplashPage: Bool { splashKind != nil }

    var splashImageURL: String? {
        guard splashKind == "image" else { return nil }
        let raw = icon.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? nil : raw
    }

    var splashHTML: String? {
        guard splashKind == "html" else { return nil }
        var raw = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix(Self.splashHTMLMarker) {
            let b64 = String(raw.dropFirst(Self.splashHTMLMarker.count))
            if let data = Data(base64Encoded: b64), let decoded = String(data: data, encoding: .utf8) {
                raw = decoded
            } else {
                return nil
            }
        }
        return raw.isEmpty ? nil : raw
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(content, forKey: .content)
        try c.encodeIfPresent(createdAt, forKey: .createdAt)
        try c.encode(official, forKey: .official)
        try c.encode(url, forKey: .url)
        try c.encode(version, forKey: .version)
        try c.encode(force, forKey: .force)
        try c.encode(popup, forKey: .popup)
        try c.encode(style, forKey: .style)
        try c.encode(icon, forKey: .icon)
        try c.encode(cancelable, forKey: .cancelable)
        try c.encode(showCancel, forKey: .showCancel)
        try c.encode(confirmText, forKey: .confirmText)
        try c.encode(confirmAction, forKey: .confirmAction)
        try c.encode(confirmValue, forKey: .confirmValue)
        try c.encode(cancelText, forKey: .cancelText)
        try c.encode(cancelAction, forKey: .cancelAction)
        try c.encode(cancelValue, forKey: .cancelValue)
        try c.encode(popupFrequency, forKey: .popupFrequency)
        try c.encode(popupPeriod, forKey: .popupPeriod)
        try c.encode(morningStart, forKey: .morningStart)
        try c.encode(morningEnd, forKey: .morningEnd)
        try c.encode(eveningStart, forKey: .eveningStart)
        try c.encode(eveningEnd, forKey: .eveningEnd)
    }
}

struct RemoteCustomSource: Codable, Equatable {
    var id: String
    var key: String
    var name: String
    var api: String
    var ext: String
    var type: Int
    var searchable: Bool
    var enabled: Bool
    var player: String? = nil
}

// MARK: - 订阅管理（持久化 + TVBox 解析）

final class SubscriptionStore: ObservableObject {
    static let shared = SubscriptionStore()
    static let builtinLiveID = "builtin-iptv"

    @Published var subscriptions: [TVBoxSubscription] = []
    @Published var liveSubscriptions: [LiveSubscription] = []
    @Published var activeSiteKey: String {
        didSet { UserDefaults.standard.set(activeSiteKey, forKey: Self.activeKey) }
    }

    private static let listKey = "anime.subscriptions.v1"
    private static let liveListKey = "anime.liveSubscriptions.v1"
    private static let activeKey = "anime.activeSite"
    private static let remoteCacheKey = "anime.remoteDisabledBuiltin"
    private static let remoteNamesCacheKey = "anime.remoteBuiltinNames"
    private static let remotePlayersCacheKey = "anime.remoteBuiltinPlayers"
    private static let remoteCustomCacheKey = "anime.remoteCustomSources"
    private static let remoteOverridesCacheKey = "anime.remoteBuiltinOverrides"
    private static let remoteSourceOrderCacheKey = "anime.remoteSourceOrder"
    private static let remoteCopyMovieCacheKey = "anime.remoteCopyMovieEnabled"
    private static let remoteBlockedCacheKey = "anime.remoteBlocked"
    private static let remoteNoticesCacheKey = "anime.remoteNotices"
    private static let remoteVipExpireCacheKey = "anime.remoteVipExpireAt"
    private static let remoteIsVipCacheKey = "anime.remoteIsVip"
    private static let remoteVipEnabledCacheKey = "anime.remoteVipEnabled"
    private static let remoteUsesServerVipCacheKey = "anime.remoteUsesServerVip"
    private static let remoteNeteaseCookieCacheKey = "anime.remoteNeteaseCookie"
    @Published private(set) var remoteNeteaseCookie: String = ""
    private static let popupShownCacheKey = "anime.popupShownNoticeIds"
    private static let popupDailyCacheKey = "anime.popupDailyShown"
    private static let popupContentCacheKey = "anime.popupContentShown"
    private static let lastReadNoticeKey = "anime.lastReadNoticeId"
    private static let dismissedNoticesKey = "anime.dismissedNoticeIds"
    private static let giftCardExpireKey = "anime.giftCardVipExpire"
    private static let giftCardUsedKey = "anime.giftCardUsedCodes"
    private static let giftCardLedgerKey = "anime.giftCardLedger"
    private static let deviceIdKey = "anime.deviceId"
    private static let remoteConfigURL = "https://ab.tizkornews.top/remote-config/config.php"

    static let deviceId: String = {
        if let saved = UserDefaults.standard.string(forKey: deviceIdKey), !saved.isEmpty { return saved }
        let newID = "ios-" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        UserDefaults.standard.set(newID, forKey: deviceIdKey)
        return newID
    }()

    @Published private(set) var remoteDisabledBuiltinKeys: Set<String> = []
    @Published private(set) var remoteBuiltinNames: [String: String] = [:]
    @Published private(set) var remoteBuiltinPlayers: [String: String] = [:]
    @Published private(set) var remoteCustomSources: [RemoteCustomSource] = []
    @Published private(set) var remoteBuiltinOverrides: [String: RemoteBuiltinOverride] = [:]
    @Published private(set) var remoteSourceOrder: [String] = []
    @Published private(set) var remoteCopyMovieEnabled = true
    @Published private(set) var remoteNotices: [RemoteNotice] = []
    @Published var activePopupNotice: RemoteNotice?
    @Published private(set) var lastReadNoticeId: String = UserDefaults.standard.string(forKey: lastReadNoticeKey) ?? ""
    @Published private(set) var dismissedNoticeIds: Set<String> = Set(UserDefaults.standard.stringArray(forKey: dismissedNoticesKey) ?? [])
    @Published private(set) var isDeviceBlocked = false
    @Published private(set) var remoteUserSourcesConfigured = false
    @Published private(set) var remoteUserDisabledSourceKeys: Set<String> = []
    @Published private(set) var isRemoteUserDeleted = false
    @Published private(set) var remoteVIPExpireAt: String?
    @Published private(set) var remoteUserLongTermGrants = false
    @Published private(set) var remoteBuiltinLiveAllowed = true
    @Published private(set) var remoteIsVip = false
    @Published private(set) var remoteVipEnabled = true
    @Published private(set) var remoteUsesServerVip = false
    @Published private(set) var remoteSupportUnread = 0
    @Published private(set) var remoteGiftCards: [RemoteGiftCard] = []
    @Published private(set) var remoteLiveSources: [RemoteLiveSource] = []
    @Published private(set) var giftCardExpireAt: String?
    @Published private(set) var giftCardLedger: [GiftCardRedemptionRecord] = []
    @Published private(set) var lastGiftCardRedeem: GiftCardRedemptionRecord?
    @Published private(set) var vipNow = Date()
    private var lastRemoteFetch = Date.distantPast
    private var hasAppliedRemoteConfig = false
    private var shownPopupNoticeIds: Set<String> = []
    private var popupDailyShown: [String: String] = [:]
    private var popupContentShown: [String: String] = [:]
    private var popupSessionShownIds: Set<String> = []

    private static func parseISO8601(_ raw: String?) -> Date? {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: raw) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: raw) { return d }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        if let d = f.date(from: raw) { return d }
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: raw)
    }

    private static func formatVIPDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }

    var remoteVIPDate: Date? { Self.parseISO8601(remoteVIPExpireAt) }
    var isVIPActive: Bool {
        guard remoteVipEnabled else { return false }
        guard let d = remoteVIPDate else { return remoteIsVip }
        return d > vipNow
    }
    var vipExpireDisplay: String? {
        guard let d = remoteVIPDate else { return nil }
        return Self.formatVIPDate(d)
    }
    var effectiveVIPDate: Date? {
        let remote = remoteVIPDate
        if remoteUsesServerVip { return remote }
        let local = Self.parseISO8601(giftCardExpireAt)
        if let remote {
            // 后台手动设置的到期时间覆盖旧到期时间；礼品卡记录会重新叠加到它之上
            if giftCardLedger.isEmpty { return remote }
            if let local { return max(remote, local) }
            return remote
        }
        return local
    }

    /// 后台删除礼品卡或修改手动 VIP 到期时间后，用本地兑换账本重新计算剩余会员时间。
    private func recalculateGiftCardVIP() {
        guard !giftCardLedger.isEmpty else { return }
        let activeCodes = Set(remoteGiftCards.map { $0.code.uppercased() })
        let active = giftCardLedger
            .filter { activeCodes.contains($0.code.uppercased()) }
            .sorted { $0.redeemedAt < $1.redeemedAt }
        if active.isEmpty {
            giftCardExpireAt = nil
            UserDefaults.standard.removeObject(forKey: Self.giftCardExpireKey)
            return
        }
        var base = remoteVIPDate
        for rec in active {
            let redeemed = Self.parseISO8601(rec.redeemedAt) ?? Date()
            let start = max(base ?? redeemed, redeemed)
            base = start.addingTimeInterval(Double(rec.days) * 86400)
        }
        guard let finalDate = base else { return }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let value = iso.string(from: finalDate)
        giftCardExpireAt = value
        UserDefaults.standard.set(value, forKey: Self.giftCardExpireKey)
    }
    var isEffectiveVIPActive: Bool {
        guard remoteVipEnabled else { return false }
        if let d = effectiveVIPDate { return d > vipNow }
        return remoteIsVip
    }

    func clearSupportUnread() {
        remoteSupportUnread = 0
    }

    func tickVIPClock() {
        let wasActive = isEffectiveVIPActive
        vipNow = Date()
        if wasActive != isEffectiveVIPActive {
            load()
            refreshRemoteConfig(force: true)
        }
    }
    var effectiveVIPExpireDisplay: String? {
        guard let d = effectiveVIPDate else { return nil }
        return Self.formatVIPDate(d)
    }

    init() {
        if let cached = UserDefaults.standard.stringArray(forKey: Self.remoteCacheKey) {
            remoteDisabledBuiltinKeys = Set(cached)
        }
        if let data = UserDefaults.standard.data(forKey: Self.remoteNamesCacheKey),
           let map = try? JSONDecoder().decode([String: String].self, from: data) {
            remoteBuiltinNames = map
        }
        if let data = UserDefaults.standard.data(forKey: Self.remotePlayersCacheKey),
           let map = try? JSONDecoder().decode([String: String].self, from: data) {
            remoteBuiltinPlayers = map
        }
        if let data = UserDefaults.standard.data(forKey: Self.remoteCustomCacheKey),
           let list = try? JSONDecoder().decode([RemoteCustomSource].self, from: data) {
            remoteCustomSources = list
        }
        if let data = UserDefaults.standard.data(forKey: Self.remoteOverridesCacheKey),
           let map = try? JSONDecoder().decode([String: RemoteBuiltinOverride].self, from: data) {
            remoteBuiltinOverrides = map
        }
        if let order = UserDefaults.standard.stringArray(forKey: Self.remoteSourceOrderCacheKey) {
            remoteSourceOrder = order
        }
        if let cachedCopy = UserDefaults.standard.object(forKey: Self.remoteCopyMovieCacheKey) as? Bool {
            remoteCopyMovieEnabled = cachedCopy
        }
        if let data = UserDefaults.standard.data(forKey: Self.remoteNoticesCacheKey),
           let list = try? JSONDecoder().decode([RemoteNotice].self, from: data) {
            remoteNotices = list
        }
        if let ids = UserDefaults.standard.stringArray(forKey: Self.popupShownCacheKey) {
            shownPopupNoticeIds = Set(ids)
        }
        if let map = UserDefaults.standard.dictionary(forKey: Self.popupDailyCacheKey) as? [String: String] {
            popupDailyShown = map
        }
        if let map = UserDefaults.standard.dictionary(forKey: Self.popupContentCacheKey) as? [String: String] {
            popupContentShown = map
        }
        isDeviceBlocked = UserDefaults.standard.bool(forKey: Self.remoteBlockedCacheKey)
        giftCardExpireAt = UserDefaults.standard.string(forKey: Self.giftCardExpireKey)
        if let data = UserDefaults.standard.data(forKey: Self.giftCardLedgerKey),
           let list = try? JSONDecoder().decode([GiftCardRedemptionRecord].self, from: data) {
            giftCardLedger = list
        }
        // 冷启动先恢复上次的会员/VIP 源可用状态，避免远程配置返回前内置源被裁剪导致选中源回退到默认源
        remoteVIPExpireAt = UserDefaults.standard.string(forKey: Self.remoteVipExpireCacheKey)
        remoteIsVip = UserDefaults.standard.bool(forKey: Self.remoteIsVipCacheKey)
        if let cachedVipEnabled = UserDefaults.standard.object(forKey: Self.remoteVipEnabledCacheKey) as? Bool {
            remoteVipEnabled = cachedVipEnabled
        }
        remoteUsesServerVip = UserDefaults.standard.bool(forKey: Self.remoteUsesServerVipCacheKey)
        let storedNeteaseCookie = UserDefaults.standard.string(forKey: Self.remoteNeteaseCookieCacheKey) ?? ""
        remoteNeteaseCookie = storedNeteaseCookie
        if !storedNeteaseCookie.isEmpty {
            Task { await NeteaseSession.shared.applyAdminCookie(storedNeteaseCookie) }
        }
        let savedActive = UserDefaults.standard.string(forKey: Self.activeKey)
        activeSiteKey = savedActive ?? "\(TVBoxSubscription.builtinID)|\(TVBoxSubscription.builtinSiteKey)"
        load()
        refreshRemoteConfig(force: true)
    }

    private func persistRemoteVIPState() {
        if let remoteVIPExpireAt, !remoteVIPExpireAt.isEmpty {
            UserDefaults.standard.set(remoteVIPExpireAt, forKey: Self.remoteVipExpireCacheKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.remoteVipExpireCacheKey)
        }
        UserDefaults.standard.set(remoteIsVip, forKey: Self.remoteIsVipCacheKey)
        UserDefaults.standard.set(remoteVipEnabled, forKey: Self.remoteVipEnabledCacheKey)
        UserDefaults.standard.set(remoteUsesServerVip, forKey: Self.remoteUsesServerVipCacheKey)
    }

    private func makeBuiltinSubscription() -> TVBoxSubscription {
        var builtin = TVBoxSubscription.builtin
        if isDeviceBlocked || isRemoteUserDeleted {
            builtin.sites = []
            return builtin
        }
        // 普通用户只显示默认源（动漫共和国 / comiccity）；开通 VIP（含礼品卡兑换）后才显示其它源
        let vipActive = isEffectiveVIPActive
        let builtinKeys = Set(builtin.sites.map { $0.key })
        var builtinSites: [TVBoxSite] = []
        // 服务器 config.php 已按默认源 / VIP / 单独授权规则过滤，客户端直接使用结果
        for site in builtin.sites where !remoteDisabledBuiltinKeys.contains(site.key) {
            if !vipActive && site.key != TVBoxSubscription.builtinSiteKey { continue }
            let customName = remoteBuiltinNames[site.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            var effectiveName = customName.isEmpty ? site.name : customName
            var effectiveType = site.type
            var effectiveApi = site.api
            var effectiveExt = site.ext
            var effectiveSearchable = site.searchable
            if let ov = remoteBuiltinOverrides[site.key] {
                let ovName = ov.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !ovName.isEmpty { effectiveName = ovName }
                let ovApi = ov.api.trimmingCharacters(in: .whitespacesAndNewlines)
                if ov.mode == "drpy" {
                    // 允许 drpy 覆盖为空内容：清空源码后不再回退到默认内置实现
                    effectiveType = 2
                    effectiveApi = ovApi.isEmpty ? "https://drpy.local/rule.js" : ovApi
                    effectiveExt = ov.ext
                    effectiveSearchable = ov.searchable
                } else if ov.mode == "cms", !ovApi.isEmpty {
                    effectiveType = ov.type
                    effectiveApi = ovApi
                    effectiveExt = ov.ext
                    effectiveSearchable = ov.searchable
                }
            }
            let defaultPlayer = (site.key == "hanxiaoquan" || site.key == "kugou") ? "music" : "auto"
            let effectivePlayer = remoteBuiltinPlayers[site.key] ?? defaultPlayer
            builtinSites.append(TVBoxSite(key: site.key, name: effectiveName, type: effectiveType, api: effectiveApi, ext: effectiveExt, searchable: effectiveSearchable, player: effectivePlayer))
        }
        var customSites: [TVBoxSite] = []
        var seen = builtinKeys
        for cs in remoteCustomSources where cs.enabled {
            if !vipActive { continue }
            let key = cs.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if key == sinzarMetaSourceKey || key == giftCardSourceKey || key == liveSourceKey { continue }
            let rawApi = cs.api.trimmingCharacters(in: .whitespacesAndNewlines)
            let extTrimmed = cs.ext.trimmingCharacters(in: .whitespacesAndNewlines)
            let api = rawApi.isEmpty && cs.type == 2 && !extTrimmed.isEmpty ? "https://drpy.local/rule.js" : rawApi
            guard !key.isEmpty, !api.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            customSites.append(TVBoxSite(key: key,
                                         name: cs.name.isEmpty ? key : cs.name,
                                         type: cs.type,
                                         api: api,
                                         ext: cs.ext,
                                         searchable: cs.searchable,
                                         player: cs.player ?? "auto"))
        }
        // 按后台「源顺序」统一排列内置源与自定义源；未下发顺序时保持 内置→自定义
        var byKey: [String: TVBoxSite] = [:]
        for site in builtinSites { byKey[site.key] = site }
        for site in customSites { byKey[site.key] = site }
        var ordered: [TVBoxSite] = []
        var added = Set<String>()
        for key in remoteSourceOrder {
            if !added.contains(key), let site = byKey[key] {
                ordered.append(site)
                added.insert(key)
            }
        }
        for site in builtinSites + customSites where !added.contains(site.key) {
            ordered.append(site)
            added.insert(site.key)
        }
        builtin.sites = ordered
        return builtin
    }

    private func validateActiveSite() {
        let parts = activeSiteKey.split(separator: "|", maxSplits: 1).map(String.init)
        if parts.count == 2,
           let sub = subscriptions.first(where: { $0.id == parts[0] }),
           sub.sites.contains(where: { $0.key == parts[1] }) {
            return
        }
        if let first = subscriptions.first(where: { !$0.sites.isEmpty }), let site = first.sites.first {
            activeSiteKey = "\(first.id)|\(site.key)"
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: Self.listKey),
           let list = try? JSONDecoder().decode([TVBoxSubscription].self, from: data) {
            subscriptions = list
        }
        // 内置订阅始终用代码里的最新定义替换，并过滤掉远程后台关闭的内置源
        subscriptions.removeAll { $0.id == TVBoxSubscription.builtinID }
        let builtin = makeBuiltinSubscription()
        if !builtin.sites.isEmpty {
            subscriptions.insert(builtin, at: 0)
        }
        // 启动时远程配置/会员状态尚未返回，先保留上次选择的源；等配置应用后再校验，
        // 避免 VIP/礼品卡用户在冷启动时被误重置为默认源。
        if hasAppliedRemoteConfig {
            validateActiveSite()
        }
        if subscriptions.count > 1 {
            save()
        }
        if let data = UserDefaults.standard.data(forKey: Self.liveListKey),
           let list = try? JSONDecoder().decode([LiveSubscription].self, from: data) {
            liveSubscriptions = list
        }
        if !liveSubscriptions.contains(where: { $0.id == Self.builtinLiveID }) {
            liveSubscriptions.insert(LiveSubscription(id: Self.builtinLiveID, name: "Greasy TV 内置直播",
                                                      url: "https://iptv.tizkornews.top/m3u",
                                                      channelCount: 0, updatedAt: 0), at: 0)
            saveLiveSubscriptions()
        }
    }

    /// 拉取远程后台的内置源开关配置（启动 / 回到前台时调用）
    func refreshRemoteConfig(force: Bool = false) {
        if !force && Date().timeIntervalSince(lastRemoteFetch) < 30 { return }
        lastRemoteFetch = Date()
        var components = URLComponents(string: Self.remoteConfigURL)
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        components?.queryItems = [
            URLQueryItem(name: "deviceId", value: Self.deviceId),
            URLQueryItem(name: "v", value: appVersion),
            URLQueryItem(name: "platform", value: "ios")
        ]
        guard let url = components?.url else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(AnimeAPI.ua, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
                guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
                var disabled = Set<String>()
                if let map = obj["builtinSources"] as? [String: Bool] {
                    for (key, enabled) in map where !enabled { disabled.insert(key) }
                } else if let arr = obj["disabledBuiltinSources"] as? [String] {
                    disabled = Set(arr)
                }
                var names: [String: String] = [:]
                if let map = obj["builtinNames"] as? [String: String] {
                    names = map
                }
                var builtinPlayers: [String: String] = [:]
                if let map = obj["builtinPlayers"] as? [String: Any] {
                    for (key, value) in map {
                        if let s = value as? String, !s.isEmpty { builtinPlayers[key] = s.lowercased() }
                    }
                }
                var sourceOrder: [String] = []
                if let order = obj["sourceOrder"] as? [String] {
                    sourceOrder = order
                } else if let order = obj["sourceOrder"] as? [Any] {
                    sourceOrder = order.compactMap { $0 as? String }
                }
                var copyMovieEnabled = true
                if let perms = obj["permissions"] as? [String: Any],
                   perms["copyMovieLink"] != nil {
                    copyMovieEnabled = remoteBoolValue(perms, keys: ["copyMovieLink"])
                } else if let userObj = obj["user"] as? [String: Any],
                          let perms = userObj["permissions"] as? [String: Any],
                          perms["copyMovieLink"] != nil {
                    copyMovieEnabled = remoteBoolValue(perms, keys: ["copyMovieLink"])
                }
                var customs: [RemoteCustomSource] = []
                var sinzarMetaOverride: RemoteBuiltinOverride?
                var giftCards: [RemoteGiftCard] = []
                var liveSources: [RemoteLiveSource] = []
                if let rawList = obj["customSources"] as? [[String: Any]] {
                    for raw in rawList {
                        let key = (raw["key"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        let rawApi = (raw["api"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        let ext = raw["ext"] as? String ?? ""
                        let name = (raw["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? key
                        let id = raw["id"] as? String ?? key
                        if key == sinzarMetaSourceKey {
                            if let data = ext.data(using: .utf8),
                               let meta = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                                let metaName = (meta["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                                if !metaName.isEmpty { names["sinzar"] = metaName }
                                if let metaPlayer = meta["player"] as? String, !metaPlayer.isEmpty {
                                    builtinPlayers["sinzar"] = metaPlayer.lowercased()
                                }
                                let metaEnabled = (meta["enabled"] as? Bool) ?? ((meta["enabled"] as? NSNumber)?.boolValue ?? true)
                                // 只允许 meta 额外关闭 sinzar，不再用 meta.enabled 覆盖服务器 builtinSources 的普通用户可见性
                                if !metaEnabled { disabled.insert("sinzar") }
                                if let ovRaw = meta["override"] as? [String: Any] {
                                    let mode = (ovRaw["mode"] as? String) ?? "default"
                                    if mode == "drpy" || mode == "cms" {
                                        let ovName = ovRaw["name"] as? String ?? ""
                                        let ovApi = ovRaw["api"] as? String ?? ""
                                        let ovExt = ovRaw["ext"] as? String ?? ""
                                        var ovType = 1
                                        if let n = ovRaw["type"] as? NSNumber { ovType = n.intValue }
                                        else if let s = ovRaw["type"] as? String, let n = Int(s) { ovType = n }
                                        let ovSearchable = (ovRaw["searchable"] as? Bool) ?? ((ovRaw["searchable"] as? NSNumber)?.boolValue ?? true)
                                        sinzarMetaOverride = RemoteBuiltinOverride(mode: mode, name: ovName, api: ovApi, ext: ovExt, type: ovType, searchable: ovSearchable)
                                    }
                                }
                            }
                            continue
                        }
                        if key == giftCardSourceKey {
                            if let data = ext.data(using: .utf8),
                               let obj = try? JSONSerialization.jsonObject(with: data) {
                                var cardList: [[String: Any]] = []
                                if let arr = obj as? [[String: Any]] { cardList = arr }
                                else if let dict = obj as? [String: Any], let arr = dict["cards"] as? [[String: Any]] { cardList = arr }
                                for item in cardList {
                                    let code = (item["code"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                                    guard !code.isEmpty else { continue }
                                    let days = (item["days"] as? NSNumber)?.intValue ?? Int(item["days"] as? String ?? "") ?? 0
                                    let expires = item["expiresAt"] as? String
                                    let note = item["note"] as? String
                                    if days > 0 {
                                        giftCards.append(RemoteGiftCard(code: code, days: days, expiresAt: expires, note: note))
                                    }
                                }
                            }
                            continue
                        }
                        if key == liveSourceKey {
                            if let data = ext.data(using: .utf8) {
                                if let list = try? JSONDecoder().decode([RemoteLiveSource].self, from: data) {
                                    liveSources = list
                                } else if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                                          let arr = dict["sources"],
                                          let arrData = try? JSONSerialization.data(withJSONObject: arr),
                                          let list = try? JSONDecoder().decode([RemoteLiveSource].self, from: arrData) {
                                    liveSources = list
                                }
                            }
                            continue
                        }
                        var type = 1
                        if let n = raw["type"] as? NSNumber { type = n.intValue }
                        else if let str = raw["type"] as? String, let n = Int(str) { type = n }
                        // 后台直接下发的 drpy 完整 JS 规则代码可能没有 api，用内置引擎占位地址兜底
                        let emptyApiFallback = type == 2 && !ext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        let api = rawApi.isEmpty && emptyApiFallback ? "https://drpy.local/rule.js" : rawApi
                        guard !key.isEmpty, !api.isEmpty else { continue }
                        let searchable = (raw["searchable"] as? Bool) ?? ((raw["searchable"] as? NSNumber)?.boolValue ?? true)
                        let enabled = (raw["enabled"] as? Bool) ?? ((raw["enabled"] as? NSNumber)?.boolValue ?? true)
                        let player = ((raw["player"] as? String) ?? "auto").lowercased()
                        customs.append(RemoteCustomSource(id: id, key: key, name: name, api: api, ext: ext,
                                                          type: type, searchable: searchable, enabled: enabled, player: player))
                    }
                }
                var overrides: [String: RemoteBuiltinOverride] = [:]
                if let rawOverrides = obj["builtinOverrides"] as? [String: [String: Any]] {
                    for (key, raw) in rawOverrides {
                        let mode = (raw["mode"] as? String) ?? "default"
                        guard mode == "cms" || mode == "drpy" else { continue }
                        let name = raw["name"] as? String ?? ""
                        let api = raw["api"] as? String ?? ""
                        let ext = raw["ext"] as? String ?? ""
                        var type = 1
                        if let n = raw["type"] as? NSNumber { type = n.intValue }
                        else if let str = raw["type"] as? String, let n = Int(str) { type = n }
                        let searchable = (raw["searchable"] as? Bool) ?? ((raw["searchable"] as? NSNumber)?.boolValue ?? true)
                        overrides[key] = RemoteBuiltinOverride(mode: mode, name: name, api: api, ext: ext, type: type, searchable: searchable)
                    }
                }
                if let ov = sinzarMetaOverride {
                    overrides["sinzar"] = ov
                }
                var userSourcesConfigured = false
                var userLongTermGrants = false
                var userDisabled = Set<String>()
                var userDeleted = false
                var userCopyMovieDisabled = false
                var vipExpire: String?
                var serverVipEnabled = true
                var serverIsVip = false
                var serverVipState = false
                if let rawLives = obj["liveSources"] as? [[String: Any]],
                   let liveData = try? JSONSerialization.data(withJSONObject: rawLives),
                   let decodedLives = try? JSONDecoder().decode([RemoteLiveSource].self, from: liveData) {
                    liveSources = decodedLives
                }
                let builtinLive = (obj["builtinLive"] as? Bool) ?? ((obj["builtinLive"] as? NSNumber)?.boolValue ?? true)
                let supportUnread = (obj["supportUnread"] as? NSNumber)?.intValue ?? (obj["supportUnread"] as? Int) ?? 0
                if let userObj = obj["user"] as? [String: Any] {
                    serverVipState = userObj["vipUntil"] != nil || userObj["isVip"] != nil || userObj["vipEnabled"] != nil
                    serverVipEnabled = (userObj["vipEnabled"] as? Bool) ?? ((userObj["vipEnabled"] as? NSNumber)?.boolValue ?? true)
                    serverIsVip = (userObj["isVip"] as? Bool) ?? ((userObj["isVip"] as? NSNumber)?.boolValue ?? false)
                    if let v = userObj["vipUntil"] as? String, !v.isEmpty { vipExpire = v }
                    if (userObj["deleted"] as? Bool) == true { userDeleted = true }
                    if let c = userObj["sourcesConfigured"] as? Bool, c { userSourcesConfigured = true }
                    if let l = userObj["longTermGrants"] as? Bool, l { userLongTermGrants = true }
                    let userName = (userObj["name"] as? String) ?? ""
                    if userName == deletedUserNameMarker { userDeleted = true }
                    var rawDisabled: [String] = []
                    if let arr = userObj["disabledSources"] as? [String] {
                        rawDisabled = arr
                    } else if let arr = userObj["disabledSources"] as? [Any] {
                        rawDisabled = arr.compactMap { $0 as? String }
                    }
                    for item in rawDisabled {
                        if item == sourcesConfiguredMarker {
                            userSourcesConfigured = true
                        } else if item == longTermGrantsMarker {
                            userLongTermGrants = true
                        } else if item == copyMovieOffMarker {
                            userCopyMovieDisabled = true
                        } else if item.hasPrefix(vipUntilPrefix) {
                            vipExpire = String(item.dropFirst(vipUntilPrefix.count))
                        } else if !item.hasPrefix("__") && !item.isEmpty {
                            userDisabled.insert(item)
                        }
                    }
                }
                if userCopyMovieDisabled { copyMovieEnabled = false }
                var notices: [RemoteNotice] = []
                if let rawNotices = obj["notices"] as? [[String: Any]] {
                    for raw in rawNotices {
                        let id = raw["id"] as? String ?? ""
                        let title = raw["title"] as? String ?? ""
                        var content = raw["content"] as? String ?? ""
                        var official = remoteBoolValue(raw, keys: ["official", "isOfficial", "is_official", "type"])
                        if let range = content.range(of: officialNoticeMarker, options: [.anchored]) {
                            official = true
                            content = String(content[range.upperBound...])
                        }
                        let url = (raw["url"] as? String) ?? (raw["link"] as? String) ?? ""
                        let version = (raw["version"] as? String) ?? ""
                        let force = (raw["force"] as? Bool) ?? ((raw["force"] as? NSNumber)?.boolValue ?? false)
                        let popup = (raw["popup"] as? Bool) ?? ((raw["popup"] as? NSNumber)?.boolValue ?? false)
                        let style = (raw["style"] as? String) ?? "classic"
                        let iconRaw = (raw["icon"] as? String) ?? ""
                        let icon = iconRaw
                        if id.isEmpty && title.isEmpty && content.isEmpty && iconRaw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
                        let cancelable = (raw["cancelable"] as? Bool) ?? ((raw["cancelable"] as? NSNumber)?.boolValue ?? true)
                        let showCancel = (raw["showCancel"] as? Bool) ?? ((raw["showCancel"] as? NSNumber)?.boolValue ?? true)
                        let confirmText = (raw["confirmText"] as? String) ?? "确定"
                        let confirmAction = (raw["confirmAction"] as? String) ?? "none"
                        let confirmValue = (raw["confirmValue"] as? String) ?? ""
                        let cancelText = (raw["cancelText"] as? String) ?? "取消"
                        let cancelAction = (raw["cancelAction"] as? String) ?? "none"
                        let cancelValue = (raw["cancelValue"] as? String) ?? ""
                        let popupFrequency = (raw["popupFrequency"] as? String) ?? "always"
                        let popupPeriod = (raw["popupPeriod"] as? String) ?? "all"
                        let morningStart = (raw["morningStart"] as? String) ?? "06:00"
                        let morningEnd = (raw["morningEnd"] as? String) ?? "12:00"
                        let eveningStart = (raw["eveningStart"] as? String) ?? "18:00"
                        let eveningEnd = (raw["eveningEnd"] as? String) ?? "23:59"
                        notices.append(RemoteNotice(id: id, title: title, content: content, createdAt: raw["createdAt"] as? String,
                                                    official: official, url: url, version: version, force: force,
                                                    popup: popup, style: style, icon: icon,
                                                    cancelable: cancelable, showCancel: showCancel,
                                                    confirmText: confirmText, confirmAction: confirmAction, confirmValue: confirmValue,
                                                    cancelText: cancelText, cancelAction: cancelAction, cancelValue: cancelValue,
                                                    popupFrequency: popupFrequency, popupPeriod: popupPeriod,
                                                    morningStart: morningStart, morningEnd: morningEnd,
                                                    eveningStart: eveningStart, eveningEnd: eveningEnd))
                    }
                }
                let blocked = (obj["blocked"] as? Bool) ?? ((obj["blocked"] as? NSNumber)?.boolValue ?? false)
                let neteaseCookie = ((obj["neteaseCookie"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                await MainActor.run {
                    self.applyRemoteConfig(disabled: disabled, names: names, builtinPlayers: builtinPlayers, customs: customs, overrides: overrides, notices: notices, blocked: blocked,
                                           userSourcesConfigured: userSourcesConfigured, userDisabled: userDisabled, userDeleted: userDeleted,
                                           vipExpire: vipExpire, giftCards: giftCards, longTermGrants: userLongTermGrants, liveSources: liveSources,
                                           builtinLive: builtinLive, vipEnabled: serverVipEnabled, isVip: serverIsVip, serverVipState: serverVipState, supportUnread: supportUnread, neteaseCookie: neteaseCookie,
                                           sourceOrder: sourceOrder, copyMovieEnabled: copyMovieEnabled)
                }
            } catch {
                // 网络失败时保留本地缓存配置
            }
        }
    }

    private func applyRemoteConfig(disabled: Set<String>, names: [String: String], builtinPlayers: [String: String], customs: [RemoteCustomSource], overrides: [String: RemoteBuiltinOverride], notices: [RemoteNotice], blocked: Bool,
                                   userSourcesConfigured: Bool, userDisabled: Set<String>, userDeleted: Bool, vipExpire: String?, giftCards: [RemoteGiftCard], longTermGrants: Bool, liveSources: [RemoteLiveSource],
                                   builtinLive: Bool, vipEnabled: Bool, isVip: Bool, serverVipState: Bool, supportUnread: Int, neteaseCookie: String,
                                   sourceOrder: [String], copyMovieEnabled: Bool) {
        hasAppliedRemoteConfig = true
        let changed = disabled != remoteDisabledBuiltinKeys || names != remoteBuiltinNames || builtinPlayers != remoteBuiltinPlayers || customs != remoteCustomSources || overrides != remoteBuiltinOverrides || blocked != isDeviceBlocked
            || userSourcesConfigured != remoteUserSourcesConfigured || userDisabled != remoteUserDisabledSourceKeys || userDeleted != isRemoteUserDeleted
            || vipExpire != remoteVIPExpireAt || giftCards != remoteGiftCards || longTermGrants != remoteUserLongTermGrants || liveSources != remoteLiveSources
            || builtinLive != remoteBuiltinLiveAllowed || vipEnabled != remoteVipEnabled || isVip != remoteIsVip || serverVipState != remoteUsesServerVip || supportUnread != remoteSupportUnread || neteaseCookie != remoteNeteaseCookie
            || sourceOrder != remoteSourceOrder || copyMovieEnabled != remoteCopyMovieEnabled
        remoteDisabledBuiltinKeys = disabled
        remoteBuiltinNames = names
        remoteBuiltinPlayers = builtinPlayers
        remoteCustomSources = customs
        remoteBuiltinOverrides = overrides
        remoteSourceOrder = sourceOrder
        remoteCopyMovieEnabled = copyMovieEnabled
        remoteNotices = notices
        isDeviceBlocked = blocked
        remoteUserSourcesConfigured = userSourcesConfigured
        remoteUserDisabledSourceKeys = userDisabled
        isRemoteUserDeleted = userDeleted
        remoteVIPExpireAt = vipExpire
        remoteUserLongTermGrants = longTermGrants
        remoteGiftCards = giftCards
        remoteLiveSources = liveSources
        remoteBuiltinLiveAllowed = builtinLive
        remoteVipEnabled = vipEnabled
        remoteIsVip = isVip
        remoteUsesServerVip = serverVipState
        remoteSupportUnread = supportUnread
        remoteNeteaseCookie = neteaseCookie
        UserDefaults.standard.set(neteaseCookie, forKey: Self.remoteNeteaseCookieCacheKey)
        UserDefaults.standard.set(sourceOrder, forKey: Self.remoteSourceOrderCacheKey)
        UserDefaults.standard.set(copyMovieEnabled, forKey: Self.remoteCopyMovieCacheKey)
        Task { await NeteaseSession.shared.applyAdminCookie(neteaseCookie) }
        persistRemoteVIPState()
        var giftChanged = false
        if serverVipState {
            if giftCardExpireAt != nil { giftCardExpireAt = nil; UserDefaults.standard.removeObject(forKey: Self.giftCardExpireKey); giftChanged = true }
        } else {
            let oldGiftExpire = giftCardExpireAt
            recalculateGiftCardVIP()
            giftChanged = oldGiftExpire != giftCardExpireAt
        }
        if let data = try? JSONEncoder().encode(notices) {
            UserDefaults.standard.set(data, forKey: Self.remoteNoticesCacheKey)
        }
        if let data = try? JSONEncoder().encode(overrides) {
            UserDefaults.standard.set(data, forKey: Self.remoteOverridesCacheKey)
        }
        UserDefaults.standard.set(blocked, forKey: Self.remoteBlockedCacheKey)
        UserDefaults.standard.set(Array(disabled).sorted(), forKey: Self.remoteCacheKey)
        if let data = try? JSONEncoder().encode(names) {
            UserDefaults.standard.set(data, forKey: Self.remoteNamesCacheKey)
        }
        if let data = try? JSONEncoder().encode(builtinPlayers) {
            UserDefaults.standard.set(data, forKey: Self.remotePlayersCacheKey)
        }
        if let data = try? JSONEncoder().encode(customs) {
            UserDefaults.standard.set(data, forKey: Self.remoteCustomCacheKey)
        }
        if changed || giftChanged {
            load()
        } else {
            validateActiveSite()
        }
        if let active = activePopupNotice {
            if let latest = remoteNotices.first(where: { $0.id == active.id }), latest.popup, !latest.isSplashPage {
                activePopupNotice = latest
            } else {
                activePopupNotice = nil
            }
        }
        presentPendingPopupIfNeeded()
    }

    private func popupDateKey(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private func popupFingerprint(_ notice: RemoteNotice) -> String {
        [notice.title, notice.content, notice.version, notice.icon, notice.style, notice.url].joined(separator: "|")
    }

    private func popupMinutes(_ raw: String, fallback: Int) -> Int {
        let parts = raw.split(separator: ":").map(String.init)
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]), (0...23).contains(h), (0...59).contains(m) else {
            return fallback
        }
        return h * 60 + m
    }

    private func popupInRange(nowMinutes: Int, start: String, end: String) -> Bool {
        let s = popupMinutes(start, fallback: 0)
        let e = popupMinutes(end, fallback: 23 * 60 + 59)
        if s <= e { return nowMinutes >= s && nowMinutes <= e }
        return nowMinutes >= s || nowMinutes <= e
    }

    private func isPopupPeriodActive(_ notice: RemoteNotice, now: Date = Date()) -> Bool {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: now)
        let current = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        switch notice.popupPeriod.lowercased() {
        case "morning":
            return popupInRange(nowMinutes: current, start: notice.morningStart, end: notice.morningEnd)
        case "evening":
            return popupInRange(nowMinutes: current, start: notice.eveningStart, end: notice.eveningEnd)
        case "morning_evening":
            return popupInRange(nowMinutes: current, start: notice.morningStart, end: notice.morningEnd)
                || popupInRange(nowMinutes: current, start: notice.eveningStart, end: notice.eveningEnd)
        default:
            return true
        }
    }

    private func isPopupEligible(_ notice: RemoteNotice) -> Bool {
        guard notice.popup, !notice.isSplashPage, !dismissedNoticeIds.contains(notice.id),
              !popupSessionShownIds.contains(notice.id),
              isPopupPeriodActive(notice) else { return false }
        switch notice.popupFrequency.lowercased() {
        case "once":
            return !shownPopupNoticeIds.contains(notice.id)
        case "daily":
            return popupDailyShown[notice.id] != popupDateKey()
        case "content":
            return popupContentShown[notice.id] != popupFingerprint(notice)
        default:
            // always：每次打开 App / 回到前台展示，同一前台会话内不重复弹
            return true
        }
    }

    /// 检查并展示后台配置的启动弹窗公告，支持一直展示/只展示一次/每日一次/有新内容展示与展示时段
    private func presentPendingPopupIfNeeded() {
        guard !isDeviceBlocked, !isRemoteUserDeleted, activePopupNotice == nil else { return }
        if let notice = remoteNotices.first(where: { isPopupEligible($0) }) {
            activePopupNotice = notice
            popupSessionShownIds.insert(notice.id)
        }
    }

    /// App 启动或回到前台时开启新的弹窗会话并立即尝试展示（后续配置刷新再更新内容）
    func beginPopupSession() {
        popupSessionShownIds.removeAll()
        presentPendingPopupIfNeeded()
    }

    func dismissPopupNotice(_ notice: RemoteNotice) {
        popupSessionShownIds.insert(notice.id)
        switch notice.popupFrequency.lowercased() {
        case "once":
            shownPopupNoticeIds.insert(notice.id)
            UserDefaults.standard.set(Array(shownPopupNoticeIds), forKey: Self.popupShownCacheKey)
        case "daily":
            popupDailyShown[notice.id] = popupDateKey()
            UserDefaults.standard.set(popupDailyShown, forKey: Self.popupDailyCacheKey)
        case "content":
            popupContentShown[notice.id] = popupFingerprint(notice)
            UserDefaults.standard.set(popupContentShown, forKey: Self.popupContentCacheKey)
        default:
            break
        }
        if activePopupNotice?.id == notice.id {
            activePopupNotice = nil
        }
    }

    var visibleNotices: [RemoteNotice] {
        remoteNotices.filter { !dismissedNoticeIds.contains($0.id) && !$0.isSplashPage }
    }

    /// 当前生效的远程开屏页（图片或自定义 HTML，后台通知 style 为 splash_image / splash_html）
    var activeSplashNotice: RemoteNotice? {
        guard !isDeviceBlocked, !isRemoteUserDeleted else { return nil }
        return remoteNotices.first { notice in
            guard let kind = notice.splashKind else { return false }
            return kind == "image" ? notice.splashImageURL != nil : notice.splashHTML != nil
        }
    }

    var hasUnreadNotice: Bool {
        guard let first = visibleNotices.first else { return false }
        return first.id != lastReadNoticeId
    }

    func markNoticesRead() {
        guard let first = visibleNotices.first else { return }
        if lastReadNoticeId != first.id {
            lastReadNoticeId = first.id
            UserDefaults.standard.set(first.id, forKey: Self.lastReadNoticeKey)
        }
    }

    func dismissNotice(_ notice: RemoteNotice) {
        dismissedNoticeIds.insert(notice.id)
        UserDefaults.standard.set(Array(dismissedNoticeIds), forKey: Self.dismissedNoticesKey)
        if lastReadNoticeId == notice.id || !visibleNotices.contains(where: { $0.id == lastReadNoticeId }) {
            let next = visibleNotices.first?.id ?? ""
            lastReadNoticeId = next
            UserDefaults.standard.set(next, forKey: Self.lastReadNoticeKey)
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(subscriptions) {
            UserDefaults.standard.set(data, forKey: Self.listKey)
        }
    }

    private func saveLiveSubscriptions() {
        if let data = try? JSONEncoder().encode(liveSubscriptions) {
            UserDefaults.standard.set(data, forKey: Self.liveListKey)
        }
    }

    /// 所有站点（带所属订阅）
    func allSites() -> [(sub: TVBoxSubscription, site: TVBoxSite)] {
        var out: [(TVBoxSubscription, TVBoxSite)] = []
        for sub in subscriptions {
            for site in sub.sites {
                out.append((sub, site))
            }
        }
        return out
    }

    var activeSite: TVBoxSite? {
        let parts = activeSiteKey.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return subscriptions.first?.sites.first }
        guard let sub = subscriptions.first(where: { $0.id == parts[0] }) else { return subscriptions.first?.sites.first }
        return sub.sites.first(where: { $0.key == parts[1] }) ?? sub.sites.first ?? subscriptions.first?.sites.first
    }

    /// 当前首页源对应的订阅 / 站点上下文（保存历史与收藏时记录来源）
    var activeSiteContext: (subID: String, key: String, name: String)? {
        let parts = activeSiteKey.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2,
              let sub = subscriptions.first(where: { $0.id == parts[0] }),
              let site = sub.sites.first(where: { $0.key == parts[1] }) else {
            if let sub = subscriptions.first, let site = sub.sites.first {
                return (sub.id, site.key, site.name)
            }
            return nil
        }
        return (sub.id, site.key, site.name)
    }

    /// 按订阅 id + 站点 key 查找具体源（聚合搜索结果跳转详情时使用）
    func site(subID: String, key: String) -> TVBoxSite? {
        guard !subID.isEmpty, !key.isEmpty else { return nil }
        if let sub = subscriptions.first(where: { $0.id == subID }),
           let site = sub.sites.first(where: { $0.key == key }) {
            return site
        }
        return nil
    }

    var activeSiteName: String {
        activeSite?.name ?? "Greasy TV"
    }

    func select(sub: TVBoxSubscription, site: TVBoxSite) {
        activeSiteKey = "\(sub.id)|\(site.key)"
    }

    func isActive(sub: TVBoxSubscription, site: TVBoxSite) -> Bool {
        activeSiteKey == "\(sub.id)|\(site.key)"
    }

    /// 直播源（独立直播订阅 + 所有 TVBox 订阅的 lives 汇总，按 url 去重）
    func allLiveSources() -> [TVBoxLive] {
        if isRemoteUserDeleted { return [] }
        var out: [TVBoxLive] = []
        var seen = Set<String>()
        for sub in subscriptions {
            for live in sub.lives where seen.insert(live.url).inserted {
                out.append(live)
            }
        }
        for liveSub in liveSubscriptions where seen.insert(liveSub.url).inserted {
            if liveSub.id == Self.builtinLiveID && !remoteBuiltinLiveAllowed { continue }
            out.append(TVBoxLive(name: liveSub.name, url: liveSub.url, group: "直播订阅", ua: "", logo: ""))
        }
        // 服务器 config.php 已按默认/VIP/单独授权过滤 liveSources
        let managed = remoteLiveSources
            .filter { $0.isEnabled }
            .sorted {
                let sa = $0.sort ?? 0, sb = $1.sort ?? 0
                if sa != sb { return sa < sb }
                return $0.name < $1.name
            }
        for src in managed where seen.insert(src.url).inserted {
            out.append(TVBoxLive(name: src.name, url: src.url, group: src.group?.isEmpty == false ? (src.group ?? "直播") : "直播", ua: "", logo: src.logo ?? ""))
        }
        return out
    }

    // MARK: 独立直播订阅管理

    func addLiveSubscription(urlString: String, name: String = "") async throws -> LiveSubscription {
        let raw = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.lowercased().hasPrefix("http") else { throw AnimeError.message("直播源地址无效（需要 http/https 链接）") }
        if liveSubscriptions.contains(where: { $0.url == raw }) {
            throw AnimeError.message("这个直播源已经添加过了")
        }
        let probe = TVBoxLive(name: name, url: raw, group: "直播订阅", ua: "", logo: "")
        let channels = try await LiveService.load(source: probe)
        let autoName: String
        let parsed = AnimeURL.make(raw)
        if !name.trimmingCharacters(in: .whitespaces).isEmpty {
            autoName = name.trimmingCharacters(in: .whitespaces)
        } else if let host = parsed?.host {
            autoName = host + (parsed?.path == "/" ? "" : (parsed?.path ?? ""))
        } else {
            autoName = "直播源"
        }
        let sub = LiveSubscription(id: UUID().uuidString, name: autoName, url: raw,
                                   channelCount: channels.count, updatedAt: Date().timeIntervalSince1970)
        liveSubscriptions.append(sub)
        saveLiveSubscriptions()
        return sub
    }

    func refreshLiveSubscription(_ sub: LiveSubscription) async throws -> LiveSubscription {
        let probe = TVBoxLive(name: sub.name, url: sub.url, group: "直播订阅", ua: "", logo: "")
        let channels = try await LiveService.load(source: probe)
        var updated = sub
        updated.channelCount = channels.count
        updated.updatedAt = Date().timeIntervalSince1970
        if let idx = liveSubscriptions.firstIndex(where: { $0.id == sub.id }) {
            liveSubscriptions[idx] = updated
            saveLiveSubscriptions()
        }
        return updated
    }

    func removeLiveSubscription(_ sub: LiveSubscription) {
        guard sub.id != Self.builtinLiveID else { return }
        liveSubscriptions.removeAll { $0.id == sub.id }
        saveLiveSubscriptions()
    }

    // MARK: 礼品卡兑换会员

    func redeemGiftCard(_ rawCode: String) async -> (ok: Bool, message: String) {
        let code = rawCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !code.isEmpty else { return (false, L("请输入礼品卡卡密")) }
        guard let url = URL(string: "https://ab.tizkornews.top/remote-config/user_api.php") else {
            return (false, L("服务器地址无效"))
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(AnimeAPI.ua, forHTTPHeaderField: "User-Agent")
        let payload: [String: Any] = ["action": "redeem_gift", "deviceId": Self.deviceId, "code": code]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return (false, L("服务器无响应"))
            }
            if (obj["ok"] as? Bool) != true {
                return (false, (obj["error"] as? String)?.isEmpty == false ? (obj["error"] as! String) : L("兑换失败"))
            }
            let msg = (obj["msg"] as? String) ?? L("兑换成功")
            if let profile = obj["profile"] as? [String: Any] {
                let vipUntil = profile["vipUntil"] as? String
                let isVip = (profile["isVip"] as? Bool) ?? ((profile["isVip"] as? NSNumber)?.boolValue ?? false)
                let vipEnabled = (profile["vipEnabled"] as? Bool) ?? true
                await MainActor.run {
                    self.remoteUsesServerVip = true
                    self.remoteVIPExpireAt = vipUntil
                    self.remoteIsVip = isVip
                    self.remoteVipEnabled = vipEnabled
                    self.persistRemoteVIPState()
                    self.giftCardExpireAt = nil
                    self.vipNow = Date()
                    self.remoteUserLongTermGrants = (profile["longTermGrants"] as? Bool) ?? self.remoteUserLongTermGrants
                }
            }
            if let red = obj["redemption"] as? [String: Any] {
                let rec = GiftCardRedemptionRecord(
                    code: (red["code"] as? String) ?? code,
                    redeemedAt: (red["redeemedAt"] as? String) ?? ISO8601DateFormatter().string(from: Date()),
                    days: (red["days"] as? NSNumber)?.intValue ?? (red["days"] as? Int) ?? 0,
                    beforeExpiry: red["before"] as? String,
                    afterExpiry: (red["after"] as? String) ?? (red["vipUntil"] as? String) ?? ""
                )
                await MainActor.run { self.lastGiftCardRedeem = rec }
            }
            await MainActor.run { self.load() }
            refreshRemoteConfig(force: true)
            return (true, msg)
        } catch {
            return (false, L("网络错误，请稍后重试"))
        }
    }

    func formatVIPDate(_ raw: String?) -> String {
        guard let d = Self.parseISO8601(raw) else { return raw ?? "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: LangStore.isUg ? "ug" : "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }

    // MARK: 订阅增删改

    @discardableResult
    func addSubscription(jsonData: Data, name: String, url: String) throws -> TVBoxSubscription {
        let sub = try SubscriptionStore.parseTVBox(jsonData, name: name, url: url)
        subscriptions.append(sub)
        save()
        return sub
    }

    func addSubscription(urlString: String) async throws -> TVBoxSubscription {
        let raw = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { throw AnimeError.message("请输入订阅地址") }

        // 支持直接粘贴 JSON 文本
        if raw.hasPrefix("{"), let data = raw.data(using: .utf8) {
            return try addSubscription(jsonData: data, name: "粘贴的订阅", url: "")
        }
        guard let url = AnimeURL.make(raw), raw.lowercased().hasPrefix("http") else {
            throw AnimeError.message("订阅地址无效")
        }
        let data = try await SubscriptionStore.fetchConfigData(raw)
        let pathName: String
        if url.lastPathComponent.isEmpty {
            pathName = url.host ?? "TVBox 订阅"
        } else {
            let component = url.lastPathComponent
            pathName = component.removingPercentEncoding ?? component
        }
        let name = (pathName as NSString).deletingPathExtension + " · " + (url.host ?? "")
        return try addSubscription(jsonData: data, name: name, url: raw)
    }

    func refresh(_ sub: TVBoxSubscription) async throws -> TVBoxSubscription {
        guard !sub.builtin, !sub.url.isEmpty else { throw AnimeError.message("该订阅无法刷新") }
        let data = try await SubscriptionStore.fetchConfigData(sub.url)
        var updated = try SubscriptionStore.parseTVBox(data, name: sub.name, url: sub.url)
        updated.id = sub.id
        if let idx = subscriptions.firstIndex(where: { $0.id == sub.id }) {
            subscriptions[idx] = updated
            save()
        }
        return updated
    }

    func remove(_ sub: TVBoxSubscription) {
        guard !sub.builtin else { return }
        subscriptions.removeAll { $0.id == sub.id }
        if activeSiteKey.hasPrefix(sub.id + "|") {
            activeSiteKey = "\(TVBoxSubscription.builtinID)|\(TVBoxSubscription.builtinSiteKey)"
        }
        validateActiveSite()
        save()
    }

    /// 带 UA 回退的订阅抓取：TVBox 订阅 / 接口经常校验 UA（okhttp / Dalvik），
    /// 浏览器 UA 会返回空内容或「非法访问，请使用TVBox来订阅配置」
    static func fetchConfigData(_ urlString: String) async throws -> Data {
        guard let url = AnimeURL.make(urlString) else { throw AnimeError.message("订阅地址无效") }
        let agents = [AnimeAPI.tvboxUA, AnimeAPI.tvboxDalvikUA, AnimeAPI.ua]
        var lastError: Error = AnimeError.message("下载订阅失败")
        for ua in agents {
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            request.setValue(ua, forHTTPHeaderField: "User-Agent")
            request.setValue("*/*", forHTTPHeaderField: "Accept")
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                    lastError = AnimeError.message("订阅返回 HTTP \(http.statusCode)")
                    continue
                }
                let text = String(data: data, encoding: .utf8) ?? ""
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    // 嗷呜等源会把 JSON 以 base64 拼在 PNG 图片末尾，二进制无法按 UTF-8 解码
                    if SubscriptionStore.extractTVBoxRoot(data) != nil { return data }
                    lastError = AnimeError.message("订阅返回为空（已尝试 TVBox UA：\(ua)）")
                    continue
                }
                if trimmed.contains("非法访问") {
                    lastError = AnimeError.message("接口拒绝访问：\(trimmed.prefix(40))")
                    continue
                }
                return data
            } catch {
                lastError = AnimeError.message("下载订阅失败：\(error.localizedDescription)")
            }
        }
        throw lastError
    }

    // MARK: TVBox JSON 解析

    private static func str(_ any: Any?) -> String {
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        if let d = any as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: d),
           let s = String(data: data, encoding: .utf8) { return s }
        if let a = any as? [Any], let data = try? JSONSerialization.data(withJSONObject: a),
           let s = String(data: data, encoding: .utf8) { return s }
        return ""
    }

    /// 兼容 TVBox 订阅的多种封装：标准 JSON、HTML 文本中夹带 JSON、
    /// 以及部分源站（如嗷呜）把 JSON base64 后拼在 PNG 图片末尾并用 `**` 分隔的格式。
    static func extractTVBoxRoot(_ data: Data) -> [String: Any]? {
        if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return root
        }
        let markerData = Data("**".utf8)
        var searchStart = data.startIndex
        while searchStart < data.endIndex,
              let marker = data.range(of: markerData, in: searchStart..<data.endIndex) {
            let tail = String(decoding: data[marker.upperBound...], as: UTF8.self)
            let base64Chars = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=")
            let cleaned = String(tail.prefix { base64Chars.contains($0) })
            if let decoded = Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters),
               let root = try? JSONSerialization.jsonObject(with: decoded) as? [String: Any] {
                return root
            }
            searchStart = marker.upperBound
        }
        let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end {
            let slice = String(text[start...end])
            if let root = try? JSONSerialization.jsonObject(with: Data(slice.utf8)) as? [String: Any] {
                return root
            }
        }
        return nil
    }

    private static func resolveRelative(_ value: String, base: URL?) -> String {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return v }
        let encoded = AnimeURL.encode(v)
        if v.hasPrefix("./") || v.hasPrefix("../") || v.hasPrefix("/") {
            guard let base else { return encoded }
            return URL(string: encoded, relativeTo: base)?.absoluteURL.absoluteString ?? encoded
        }
        return encoded
    }

    static func parseTVBox(_ data: Data, name: String, url: String) throws -> TVBoxSubscription {
        guard let root = extractTVBoxRoot(data) else {
            throw AnimeError.message("不是有效的 TVBox 订阅 JSON（返回可能是 HTML、加密数据或纯文本）")
        }
        guard root["sites"] != nil || root["lives"] != nil || root["parses"] != nil else {
            throw AnimeError.message("JSON 中未找到 sites / lives / parses 字段")
        }
        let baseURL = AnimeURL.make(url)
        var sites: [TVBoxSite] = []
        if let rawSites = root["sites"] as? [[String: Any]] {
            for row in rawSites {
                let key = str(row["key"])
                let siteName = str(row["name"])
                guard !key.isEmpty || !siteName.isEmpty else { continue }
                let api = resolveRelative(str(row["api"]), base: baseURL)
                let ext = resolveRelative(str(row["ext"]), base: baseURL)
                let type = (row["type"] as? NSNumber)?.intValue
                let searchable = (row["searchable"] as? NSNumber)?.boolValue ?? true
                sites.append(TVBoxSite(key: key, name: siteName.isEmpty ? key : siteName, type: type,
                                       api: api, ext: ext, searchable: searchable))
            }
        }
        var lives: [TVBoxLive] = []
        if let rawLives = root["lives"] as? [[String: Any]] {
            for row in rawLives {
                let liveName = str(row["name"])
                let liveURL = str(row["url"])
                let group = str(row["group"])
                let ua = str(row["ua"])
                let logo = str(row["logo"])
                guard !liveURL.isEmpty else { continue }
                lives.append(TVBoxLive(name: liveName.isEmpty ? group : liveName, url: liveURL,
                                       group: group, ua: ua, logo: logo))
            }
        }
        var parses: [TVBoxParse] = []
        if let rawParses = root["parses"] as? [[String: Any]] {
            for row in rawParses {
                let pname = str(row["name"])
                let purl = str(row["url"])
                guard !pname.isEmpty || !purl.isEmpty else { continue }
                parses.append(TVBoxParse(name: pname, url: purl, type: (row["type"] as? NSNumber)?.intValue))
            }
        }
        let spider = resolveRelative(str(root["spider"]), base: baseURL)
        return TVBoxSubscription(id: UUID().uuidString,
                                 name: name.isEmpty ? "TVBox 订阅" : name,
                                 url: url,
                                 builtin: false,
                                 updatedAt: Date().timeIntervalSince1970,
                                 sites: sites,
                                 lives: lives,
                                 parses: parses,
                                 spider: spider.isEmpty ? nil : spider)
    }
}
