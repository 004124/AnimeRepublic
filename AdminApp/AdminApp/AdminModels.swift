import Foundation

// MARK: - 时间显示（服务端 UTC ISO 时间统一转换为北京时间）

enum AdminTime {
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let plainUTC: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static let beijingDisplay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.timeZone = TimeZone(identifier: "Asia/Shanghai")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    static func parse(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let d = isoFractional.date(from: text) { return d }
        if let d = isoBasic.date(from: text) { return d }
        return plainUTC.date(from: text)
    }

    static func format(_ date: Date) -> String {
        beijingDisplay.string(from: date)
    }

    static func format(_ raw: String?) -> String? {
        guard let date = parse(raw) else { return nil }
        return beijingDisplay.string(from: date)
    }
}

struct AdminPermissions: Codable, Hashable {
    var toggleSources: Bool
    var addSources: Bool
    var editSources: Bool
    var deleteSources: Bool
    var copyMovieLink: Bool

    init(toggleSources: Bool, addSources: Bool, editSources: Bool, deleteSources: Bool, copyMovieLink: Bool = true) {
        self.toggleSources = toggleSources
        self.addSources = addSources
        self.editSources = editSources
        self.deleteSources = deleteSources
        self.copyMovieLink = copyMovieLink
    }

    enum CodingKeys: String, CodingKey {
        case toggleSources, addSources, editSources, deleteSources, copyMovieLink
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        toggleSources = try c.decodeIfPresent(Bool.self, forKey: .toggleSources) ?? true
        addSources = try c.decodeIfPresent(Bool.self, forKey: .addSources) ?? true
        editSources = try c.decodeIfPresent(Bool.self, forKey: .editSources) ?? true
        deleteSources = try c.decodeIfPresent(Bool.self, forKey: .deleteSources) ?? true
        copyMovieLink = try c.decodeIfPresent(Bool.self, forKey: .copyMovieLink) ?? true
    }

    static let all = AdminPermissions(toggleSources: true, addSources: true, editSources: true, deleteSources: true, copyMovieLink: true)
    static let none = AdminPermissions(toggleSources: false, addSources: false, editSources: false, deleteSources: false, copyMovieLink: false)
}

enum AdminUserMeta {
    static let configuredMarker = "__sources_configured__"
    static let deletedName = "__deleted_user__"
    static let vipUntilPrefix = "__vip_until__="
    static let vipConfiguredMarker = "__vip_configured__"
    static let longTermGrantsMarker = "__long_term_grants__"
    /// 兼容旧服务端：关闭“复制影片链接”权限时写入 disabledSources 的标记
    static let copyMovieOffMarker = "perm_copy_movie_link_off"
}

struct AdminUser: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var nickname: String?
    var bio: String?
    var avatarUrl: String?
    var firstSeen: String?
    var lastSeen: String?
    var version: String
    var disabledSources: [String]
    var permissions: AdminPermissions
    var blocked: Bool
    var relLast: String?
    var deleted: Bool?
    var vipEnabled: Bool?
    var vipManualUntil: String?
    var vipUntil: String?
    var isVip: Bool?
    var longTermGrants: Bool?
    var sourcesConfigured: Bool?

    var displayName: String {
        if let nick = nickname?.trimmingCharacters(in: .whitespacesAndNewlines), !nick.isEmpty { return nick }
        return name.isEmpty ? "未命名设备" : name
    }
    var bioText: String { bio?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
    var initial: String {
        let s = displayName
        return String(s.prefix(1)).uppercased()
    }
    var isDeleted: Bool { deleted == true || name == AdminUserMeta.deletedName }
    var sourceDisabledKeys: [String] {
        disabledSources.filter { !$0.hasPrefix("__") && $0 != AdminUserMeta.copyMovieOffMarker }
    }
    var effectiveCopyMovieLink: Bool {
        permissions.copyMovieLink && !disabledSources.contains(AdminUserMeta.copyMovieOffMarker)
    }
    var hasConfiguredSources: Bool {
        sourcesConfigured == true || disabledSources.contains(AdminUserMeta.configuredMarker) || !sourceDisabledKeys.isEmpty
    }
    var vipExpireRaw: String? {
        if let v = vipManualUntil, !v.isEmpty { return v }
        guard let item = disabledSources.first(where: { $0.hasPrefix(AdminUserMeta.vipUntilPrefix) }) else { return nil }
        return String(item.dropFirst(AdminUserMeta.vipUntilPrefix.count))
    }
    var vipExpireDate: Date? {
        guard let raw = vipExpireRaw else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: raw) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: raw) { return d }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.date(from: raw)
    }
    var isVIPActive: Bool {
        if let v = isVip { return v }
        guard let d = vipExpireDate else { return false }
        return d > Date()
    }
    var vipExpireLabel: String? {
        if let raw = vipUntil, !raw.isEmpty, let d = parseISO(raw) { return format(d) }
        guard let d = vipExpireDate else { return nil }
        return format(d)
    }
    private func parseISO(_ raw: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: raw) { return d }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: raw)
    }
    private func format(_ d: Date) -> String {
        AdminTime.format(d)
    }

    var firstSeenLabel: String {
        if let label = AdminTime.format(firstSeen) { return label }
        if let raw = firstSeen, !raw.isEmpty { return raw }
        return "未知"
    }

    var lastSeenLabel: String {
        if let label = AdminTime.format(lastSeen) { return label }
        if let raw = lastSeen, !raw.isEmpty { return raw }
        return "从未"
    }
}

struct BuiltinSource: Codable, Identifiable, Hashable {
    let key: String
    var name: String
    var enabled: Bool
    var player: String?
    var overrideMode: String?
    var overrideName: String?
    var overrideApi: String?
    var overrideExt: String?
    var overrideType: Int?
    var overrideSearchable: Bool?
    var hasOverridePrev: Bool?
    var defaultCode: String?
    var id: String { key }

    var mode: String { overrideMode ?? "default" }
    var playerMode: String {
        let p = (player ?? "auto").lowercased()
        return (p == "music" || p == "video") ? p : "auto"
    }
}

extension BuiltinSource {
    init(key: String, name: String, enabled: Bool, defaultCode: String?, player: String? = nil) {
        self.key = key
        self.name = name
        self.enabled = enabled
        self.player = player
        self.overrideMode = nil
        self.overrideName = nil
        self.overrideApi = nil
        self.overrideExt = nil
        self.overrideType = nil
        self.overrideSearchable = nil
        self.hasOverridePrev = nil
        self.defaultCode = defaultCode
    }
}

struct CustomSource: Codable, Identifiable, Hashable {
    let id: String
    var key: String
    var name: String
    var api: String
    var ext: String
    var type: Int
    var searchable: Bool
    var enabled: Bool
    var player: String?
    var createdAt: String?
    var expiresAt: String?
    var expired: Bool?
    var expiryLabel: String?

    var playerMode: String {
        let p = (player ?? "auto").lowercased()
        return (p == "music" || p == "video") ? p : "auto"
    }
}

struct AdminSourceOption: Codable, Identifiable, Hashable {
    let key: String
    let label: String
    var id: String { key }
}

enum AdminNoticeMarker {
    static let official = "\u{200B}\u{200C}\u{200D}"
    static let sinzarMetaKey = "sinzar_meta_sync"
    static let giftCardKey = "gift_cards_sync"
    static let liveSourceKey = "live_sources_sync"
}

struct AdminLiveSource: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var group: String
    var url: String
    var logo: String
    var sort: Int
    var enabled: Bool
    var visibleDefault: Bool
    var visibleVIP: Bool
    var note: String
    var createdAt: String
    var updatedAt: String
}

struct AdminGiftCard: Codable, Identifiable, Hashable {
    var code: String
    var days: Int
    var expiresAt: String?
    var note: String?
    var id: String { code }
}

struct AdminNotice: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var content: String
    var createdAt: String?
    var active: Bool
    var official: Bool?
    var isOfficial: Bool?
    var url: String?
    var version: String?
    var force: Bool?
    var popup: Bool?
    var style: String?
    var icon: String?
    var cancelable: Bool?
    var showCancel: Bool?
    var confirmText: String?
    var confirmAction: String?
    var confirmValue: String?
    var cancelText: String?
    var cancelAction: String?
    var cancelValue: String?
    var popupFrequency: String?
    var popupPeriod: String?
    var morningStart: String?
    var morningEnd: String?
    var eveningStart: String?
    var eveningEnd: String?

    var isOfficialNotice: Bool {
        if let official { return official }
        if let isOfficial { return isOfficial }
        return false
    }

    enum CodingKeys: String, CodingKey {
        case id, title, content, createdAt, active, official, isOfficial, url, version, force, popup, style
        case icon, cancelable, showCancel, confirmText, confirmAction, confirmValue, cancelText, cancelAction, cancelValue
        case popupFrequency, popupPeriod, morningStart, morningEnd, eveningStart, eveningEnd
    }

    init(id: String, title: String, content: String, createdAt: String?, active: Bool,
         official: Bool? = nil, isOfficial: Bool? = nil, url: String? = nil, version: String? = nil, force: Bool? = nil,
         popup: Bool? = nil, style: String? = nil, icon: String? = nil, cancelable: Bool? = nil, showCancel: Bool? = nil,
         confirmText: String? = nil, confirmAction: String? = nil, confirmValue: String? = nil,
         cancelText: String? = nil, cancelAction: String? = nil, cancelValue: String? = nil,
         popupFrequency: String? = nil, popupPeriod: String? = nil,
         morningStart: String? = nil, morningEnd: String? = nil, eveningStart: String? = nil, eveningEnd: String? = nil) {
        self.id = id
        self.title = title
        self.content = content
        self.createdAt = createdAt
        self.active = active
        self.official = official
        self.isOfficial = isOfficial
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

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        var decodedContent = try c.decodeIfPresent(String.self, forKey: .content) ?? ""
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        active = try c.decodeIfPresent(Bool.self, forKey: .active) ?? true
        official = Self.flexibleBool(c, key: .official)
        isOfficial = Self.flexibleBool(c, key: .isOfficial)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        version = try c.decodeIfPresent(String.self, forKey: .version)
        force = try c.decodeIfPresent(Bool.self, forKey: .force)
        popup = try c.decodeIfPresent(Bool.self, forKey: .popup)
        style = try c.decodeIfPresent(String.self, forKey: .style)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        cancelable = try c.decodeIfPresent(Bool.self, forKey: .cancelable)
        showCancel = try c.decodeIfPresent(Bool.self, forKey: .showCancel)
        confirmText = try c.decodeIfPresent(String.self, forKey: .confirmText)
        confirmAction = try c.decodeIfPresent(String.self, forKey: .confirmAction)
        confirmValue = try c.decodeIfPresent(String.self, forKey: .confirmValue)
        cancelText = try c.decodeIfPresent(String.self, forKey: .cancelText)
        cancelAction = try c.decodeIfPresent(String.self, forKey: .cancelAction)
        cancelValue = try c.decodeIfPresent(String.self, forKey: .cancelValue)
        popupFrequency = try c.decodeIfPresent(String.self, forKey: .popupFrequency)
        popupPeriod = try c.decodeIfPresent(String.self, forKey: .popupPeriod)
        morningStart = try c.decodeIfPresent(String.self, forKey: .morningStart)
        morningEnd = try c.decodeIfPresent(String.self, forKey: .morningEnd)
        eveningStart = try c.decodeIfPresent(String.self, forKey: .eveningStart)
        eveningEnd = try c.decodeIfPresent(String.self, forKey: .eveningEnd)
        if let range = decodedContent.range(of: AdminNoticeMarker.official, options: [.anchored]) {
            decodedContent = String(decodedContent[range.upperBound...])
            if official == nil { official = true }
        }
        content = decodedContent
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(content, forKey: .content)
        try c.encodeIfPresent(createdAt, forKey: .createdAt)
        try c.encode(active, forKey: .active)
        try c.encodeIfPresent(official, forKey: .official)
        try c.encodeIfPresent(isOfficial, forKey: .isOfficial)
        try c.encodeIfPresent(url, forKey: .url)
        try c.encodeIfPresent(version, forKey: .version)
        try c.encodeIfPresent(force, forKey: .force)
        try c.encodeIfPresent(popup, forKey: .popup)
        try c.encodeIfPresent(style, forKey: .style)
        try c.encodeIfPresent(icon, forKey: .icon)
        try c.encodeIfPresent(cancelable, forKey: .cancelable)
        try c.encodeIfPresent(showCancel, forKey: .showCancel)
        try c.encodeIfPresent(confirmText, forKey: .confirmText)
        try c.encodeIfPresent(confirmAction, forKey: .confirmAction)
        try c.encodeIfPresent(confirmValue, forKey: .confirmValue)
        try c.encodeIfPresent(cancelText, forKey: .cancelText)
        try c.encodeIfPresent(cancelAction, forKey: .cancelAction)
        try c.encodeIfPresent(cancelValue, forKey: .cancelValue)
        try c.encodeIfPresent(popupFrequency, forKey: .popupFrequency)
        try c.encodeIfPresent(popupPeriod, forKey: .popupPeriod)
        try c.encodeIfPresent(morningStart, forKey: .morningStart)
        try c.encodeIfPresent(morningEnd, forKey: .morningEnd)
        try c.encodeIfPresent(eveningStart, forKey: .eveningStart)
        try c.encodeIfPresent(eveningEnd, forKey: .eveningEnd)
    }

    private static func flexibleBool(_ c: KeyedDecodingContainer<CodingKeys>, key: CodingKeys) -> Bool? {
        if let b = try? c.decodeIfPresent(Bool.self, forKey: key) { return b }
        if let n = try? c.decodeIfPresent(Int.self, forKey: key) { return n != 0 }
        if let s = try? c.decodeIfPresent(String.self, forKey: key) {
            let v = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if v == "1" || v == "true" || v == "yes" || v == "official" || v == "官方" { return true }
            if v == "0" || v == "false" || v == "no" || v == "normal" || v == "普通" { return false }
        }
        return nil
    }
}

struct AdminStats: Codable, Hashable {
    let totalUsers: Int
    let blockedUsers: Int
    let active24h: Int
    let builtinEnabled: Int
    let builtinTotal: Int
    let customEnabled: Int
    let customTotal: Int
}

struct AdminState: Codable, Hashable {
    var updatedAt: String?
    var avatarUrl: String
    var configUrl: String
    var neteaseCookie: String?
    var builtin: [BuiltinSource]
    var customSources: [CustomSource]
    var sourceOrder: [String]?
    var users: [AdminUser]
    var notices: [AdminNotice]
    var liveSources: [AdminLiveSource]?
    var giftCards: [AdminGiftCard]?
    var allSources: [AdminSourceOption]
    var stats: AdminStats
}

struct AdminSupportMessage: Codable, Identifiable, Hashable {
    var id: String
    var deviceId: String?
    var sender: String
    var text: String
    var createdAt: String?
    var readUser: Bool?
    var readAdmin: Bool?
    var recalled: Bool?

    var timeLabel: String {
        if let label = AdminTime.format(createdAt) { return label }
        return createdAt ?? ""
    }

    var metaLine: String {
        let who = sender == "admin" ? "客服" : "用户"
        return who + " · " + timeLabel
    }
}

struct AdminSupportConversation: Codable, Identifiable, Hashable {
    var deviceId: String
    var name: String?
    var nickname: String?
    var avatarUrl: String?
    var unreadAdmin: Int?
    var lastAt: String?
    var messages: [AdminSupportMessage]?
    var id: String { deviceId }

    var lastAtLabel: String {
        if let label = AdminTime.format(lastAt) { return label }
        return lastAt ?? ""
    }
}

struct AdminAPIResponse: Codable {
    let ok: Bool
    let msg: String?
    let error: String?
    let state: AdminState?
    let conversations: [AdminSupportConversation]?
    let message: AdminSupportMessage?
}
