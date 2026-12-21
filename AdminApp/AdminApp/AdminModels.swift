import Foundation

struct AdminPermissions: Codable, Hashable {
    var toggleSources: Bool
    var addSources: Bool
    var editSources: Bool
    var deleteSources: Bool

    static let all = AdminPermissions(toggleSources: true, addSources: true, editSources: true, deleteSources: true)
    static let none = AdminPermissions(toggleSources: false, addSources: false, editSources: false, deleteSources: false)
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

    var displayName: String {
        if let nick = nickname?.trimmingCharacters(in: .whitespacesAndNewlines), !nick.isEmpty { return nick }
        return name.isEmpty ? "未命名设备" : name
    }
    var bioText: String { bio?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
    var initial: String {
        let s = displayName
        return String(s.prefix(1)).uppercased()
    }
}

struct BuiltinSource: Codable, Identifiable, Hashable {
    let key: String
    var name: String
    var enabled: Bool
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
}

extension BuiltinSource {
    init(key: String, name: String, enabled: Bool, defaultCode: String?) {
        self.key = key
        self.name = name
        self.enabled = enabled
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
    var createdAt: String?
    var expiresAt: String?
    var expired: Bool?
    var expiryLabel: String?
}

struct AdminSourceOption: Codable, Identifiable, Hashable {
    let key: String
    let label: String
    var id: String { key }
}

struct AdminNotice: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var content: String
    var createdAt: String?
    var active: Bool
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
    var builtin: [BuiltinSource]
    var customSources: [CustomSource]
    var users: [AdminUser]
    var notices: [AdminNotice]
    var allSources: [AdminSourceOption]
    var stats: AdminStats
}

struct AdminAPIResponse: Codable {
    let ok: Bool
    let msg: String?
    let error: String?
    let state: AdminState?
}
