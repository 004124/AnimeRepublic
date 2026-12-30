import Foundation

enum AdminAPIError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        }
    }
}

private struct LocalBuiltinOverride: Codable {
    var mode: String
    var name: String
    var api: String
    var ext: String
    var type: Int
    var searchable: Bool
}

final class AdminAPI {
    static let shared = AdminAPI()
    private let baseURL = URL(string: "https://ab.tizkornews.top/remote-config/admin_api.php")!
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = .shared
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        session = URLSession(configuration: config)
    }

    func call(action: String, extra: [String: Any] = [:]) async throws -> AdminAPIResponse {
        var payload = extra
        payload["action"] = action
        var request = URLRequest(url: baseURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("GreasyAdmin-iOS", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AdminAPIError.message("服务器无响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AdminAPIError.message("服务器错误 HTTP \(http.statusCode)")
        }
        do {
            return try JSONDecoder().decode(AdminAPIResponse.self, from: data)
        } catch {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw AdminAPIError.message("数据解析失败：\(text.prefix(80))")
        }
    }

    /// 使用网页端同一个登录入口（admin.php 表单）建立 PHPSESSID 会话，
    /// 解决部分服务器上 admin_api.php 的 login 动作拒绝正确账号密码的问题。
    func webLogin(username: String, password: String) async throws -> Bool {
        guard let url = URL(string: "https://ab.tizkornews.top/remote-config/admin.php") else {
            throw AdminAPIError.message("登录地址无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue("GreasyAdmin-iOS", forHTTPHeaderField: "User-Agent")
        request.setValue("https://ab.tizkornews.top", forHTTPHeaderField: "Origin")
        request.setValue("https://ab.tizkornews.top/remote-config/admin.php", forHTTPHeaderField: "Referer")
        func encode(_ s: String) -> String {
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        }
        request.httpBody = "action=login&username=\(encode(username))&password=\(encode(password))".data(using: .utf8)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AdminAPIError.message("服务器无响应")
        }
        let html = String(data: data, encoding: .utf8) ?? ""
        if html.contains("id=\"loginForm\"") || html.contains("账号或密码错误") || html.contains("class=\"err\"") {
            return false
        }
        return true
    }

    func uploadAvatar(data: Data, filename: String, mime: String) async throws -> AdminAPIResponse {
        let boundary = "----GreasyAdminBoundary\(Int(Date().timeIntervalSince1970 * 1000))"
        var body = Data()
        func append(_ s: String) { body.append(Data(s.utf8)) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"action\"\r\n\r\n")
        append("upload_avatar\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"avatar\"; filename=\"\(filename)\"\r\n")
        append("Content-Type: \(mime)\r\n\r\n")
        body.append(data)
        append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: baseURL)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("GreasyAdmin-iOS", forHTTPHeaderField: "User-Agent")
        request.httpBody = body
        let (resData, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AdminAPIError.message("头像上传失败")
        }
        return try JSONDecoder().decode(AdminAPIResponse.self, from: resData)
    }
}

@MainActor
final class AdminStore: ObservableObject {
    @Published var state: AdminState?
    @Published var isLoggedIn = false
    @Published var isLoading = false
    @Published var bootstrapped = false
    @Published var errorText: String?
    @Published var toast: String?
    private var clearToastTask: Task<Void, Never>?
    private let savedUserKey = "admin.savedUser"
    private let savedPassKey = "admin.savedPass"

    func showToast(_ text: String) {
        toast = text
        clearToastTask?.cancel()
        clearToastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if !Task.isCancelled { await MainActor.run { self?.toast = nil } }
        }
    }

    func bootstrap() async {
        if bootstrapped { return }
        // 先结束启动加载态，避免服务器超时或无法连接时一直卡在加载动画
        bootstrapped = true
        var reachable = false
        do {
            let resp = try await AdminAPI.shared.call(action: "state")
            reachable = true
            if resp.ok, let st = resp.state {
                state = st
                isLoggedIn = true
                errorText = nil
                return
            }
        } catch {
            errorText = "无法连接后台服务器，请检查网络或服务器状态"
        }
        // 只有服务器可访问但未登录时，才尝试使用已保存的账号密码自动登录
        let savedUser = UserDefaults.standard.string(forKey: savedUserKey) ?? ""
        let savedPass = UserDefaults.standard.string(forKey: savedPassKey) ?? ""
        if reachable && !savedUser.isEmpty && !savedPass.isEmpty {
            if await login(username: savedUser, password: savedPass, remember: true) {
                return
            }
        }
        isLoggedIn = false
    }

    private func saveCredentials(username: String, password: String, remember: Bool) {
        if remember {
            UserDefaults.standard.set(username, forKey: savedUserKey)
            UserDefaults.standard.set(password, forKey: savedPassKey)
        } else {
            UserDefaults.standard.removeObject(forKey: savedUserKey)
            UserDefaults.standard.removeObject(forKey: savedPassKey)
        }
    }

    func login(username: String, password: String, remember: Bool = true) async -> Bool {
        isLoading = true
        errorText = nil
        do {
            // 先走网页端 admin.php 表单登录，与网页端共用同一套账号密码与 PHP 会话
            let webOK = try await AdminAPI.shared.webLogin(username: username, password: password)
            if webOK {
                let st = try await AdminAPI.shared.call(action: "state")
                if st.ok, let s = st.state {
                    saveCredentials(username: username, password: password, remember: remember)
                    state = s
                    isLoggedIn = true
                    isLoading = false
                    return true
                }
            }
        } catch {
            // 网络不可达时不再重复等待第二个接口
            errorText = "无法连接后台服务器，请检查网络或服务器状态"
            isLoading = false
            return false
        }
        do {
            // 兼容旧服务端：网页登录失败时再尝试 admin_api.php 的 JSON 登录
            let resp = try await AdminAPI.shared.call(action: "login", extra: ["username": username, "password": password])
            if resp.ok {
                saveCredentials(username: username, password: password, remember: remember)
                let st = try await AdminAPI.shared.call(action: "state")
                if st.ok, let s = st.state {
                    state = s
                    isLoggedIn = true
                    isLoading = false
                    return true
                }
                errorText = st.error ?? "读取数据失败"
            } else {
                errorText = resp.error?.isEmpty == false ? resp.error : "账号或密码错误"
            }
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
        return false
    }

    func logout() async {
        _ = try? await AdminAPI.shared.call(action: "logout")
        state = nil
        isLoggedIn = false
        errorText = nil
        UserDefaults.standard.removeObject(forKey: savedUserKey)
        UserDefaults.standard.removeObject(forKey: savedPassKey)
    }

    private func perform(_ action: String, extra: [String: Any] = [:]) async -> Bool {
        isLoading = true
        errorText = nil
        do {
            let resp = try await AdminAPI.shared.call(action: action, extra: extra)
            if resp.ok {
                if let st = resp.state { state = st }
                if let msg = resp.msg, !msg.isEmpty { showToast(msg) }
                isLoading = false
                return true
            } else {
                errorText = resp.error?.isEmpty == false ? resp.error : (resp.msg ?? "操作失败")
            }
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
        return false
    }

    func saveNeteaseCookie(_ cookie: String) async -> Bool {
        await perform("save_netease_cookie", extra: ["neteaseCookie": cookie])
    }

    private let localSinzarEnabledKey = "admin.localBuiltin.sinzar.enabled"
    private let localSinzarNameKey = "admin.localBuiltin.sinzar.name"
    private let localSinzarPlayerKey = "admin.localBuiltin.sinzar.player"
    private let localBuiltinOverridesKey = "admin.localBuiltin.overrides"

    private func loadLocalBuiltinOverrides() -> [String: LocalBuiltinOverride] {
        guard let data = UserDefaults.standard.data(forKey: localBuiltinOverridesKey) else { return [:] }
        return (try? JSONDecoder().decode([String: LocalBuiltinOverride].self, from: data)) ?? [:]
    }

    private func saveLocalBuiltinOverrides(_ overrides: [String: LocalBuiltinOverride]) {
        if let data = try? JSONEncoder().encode(overrides) {
            UserDefaults.standard.set(data, forKey: localBuiltinOverridesKey)
        }
    }

    private func applyLocalOverride(_ ov: LocalBuiltinOverride, to item: inout BuiltinSource) {
        item.overrideMode = ov.mode
        item.overrideName = ov.name
        item.overrideApi = ov.api
        item.overrideExt = ov.ext
        item.overrideType = ov.type
        item.overrideSearchable = ov.searchable
    }

    private func touchStateForRefresh() {
        if var st = state {
            let formatter = ISO8601DateFormatter()
            st.updatedAt = formatter.string(from: Date())
            state = st
        }
    }

    /// 本地内置 Sinzar 的默认 JS 规则源码（Resources/sinzar.js），供后台查看与编辑覆盖
    static let localSinzarDefaultCode: String = {
        if let path = Bundle.main.path(forResource: "sinzar", ofType: "js"),
           let src = try? String(contentsOfFile: path, encoding: .utf8) {
            return src
        }
        return ""
    }()

    /// 本地内置源 Sinzar（后台尚未配置该 key 时由管理端直接展示与保存）
    func localSinzarSource() -> BuiltinSource {
        let defaults = UserDefaults.standard
        let enabled = defaults.object(forKey: localSinzarEnabledKey) == nil ? true : defaults.bool(forKey: localSinzarEnabledKey)
        let savedName = (defaults.string(forKey: localSinzarNameKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let savedPlayer = defaults.string(forKey: localSinzarPlayerKey) ?? "auto"
        return BuiltinSource(key: "sinzar",
                             name: savedName.isEmpty ? "Sinzar 影视" : savedName,
                             enabled: enabled,
                             defaultCode: AdminStore.localSinzarDefaultCode,
                             player: savedPlayer)
    }

    var mergedBuiltinSources: [BuiltinSource] {
        var list = state?.builtin ?? []
        if let idx = list.firstIndex(where: { $0.key == "sinzar" }) {
            let cur = list[idx].defaultCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if cur.isEmpty {
                list[idx].defaultCode = AdminStore.localSinzarDefaultCode
            }
        } else {
            list.append(localSinzarSource())
        }
        let localOverrides = loadLocalBuiltinOverrides()
        for i in list.indices {
            if let ov = localOverrides[list[i].key] {
                applyLocalOverride(ov, to: &list[i])
            }
        }
        return list
    }

    /// 所有显示源（内置 + 自定义，排除隐藏同步源）的统一显示顺序
    var visibleSourceOrder: [String] {
        let hidden: Set<String> = [
            AdminNoticeMarker.sinzarMetaKey,
            AdminNoticeMarker.giftCardKey,
            AdminNoticeMarker.liveSourceKey
        ]
        let builtinKeys = mergedBuiltinSources.map { $0.key }
        let customKeys = (state?.customSources ?? [])
            .filter { !hidden.contains($0.key) }
            .map { $0.key }
        let valid = Set(builtinKeys + customKeys)
        var order = (state?.sourceOrder ?? []).filter { valid.contains($0) }
        for key in builtinKeys where !order.contains(key) { order.append(key) }
        for key in customKeys where !order.contains(key) { order.append(key) }
        return order
    }

    func sourcePosition(_ key: String) -> Int? {
        guard let idx = visibleSourceOrder.firstIndex(of: key) else { return nil }
        return idx + 1
    }

    var orderedBuiltinSources: [BuiltinSource] {
        let order = visibleSourceOrder
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { pair in (pair.element, pair.offset) })
        return mergedBuiltinSources.sorted { (rank[$0.key] ?? Int.max) < (rank[$1.key] ?? Int.max) }
    }

    var orderedCustomSources: [CustomSource] {
        let hidden: Set<String> = [
            AdminNoticeMarker.sinzarMetaKey,
            AdminNoticeMarker.giftCardKey,
            AdminNoticeMarker.liveSourceKey
        ]
        let order = visibleSourceOrder
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { pair in (pair.element, pair.offset) })
        return (state?.customSources ?? [])
            .filter { !hidden.contains($0.key) }
            .sorted { (rank[$0.key] ?? Int.max) < (rank[$1.key] ?? Int.max) }
    }

    /// 上移 / 下移源（offset = -1 / +1），跨内置源与自定义源统一调整显示位置
    func moveSource(key: String, by offset: Int) async -> Bool {
        var order = visibleSourceOrder
        guard let idx = order.firstIndex(of: key) else { return false }
        let target = idx + offset
        guard order.indices.contains(target) else { return false }
        order.swapAt(idx, target)
        return await perform("save_source_order", extra: ["order": order])
    }

    var mergedAllSources: [AdminSourceOption] {
        var list = (state?.allSources ?? []).filter {
            $0.key != AdminNoticeMarker.sinzarMetaKey && $0.key != AdminNoticeMarker.giftCardKey && $0.key != AdminNoticeMarker.liveSourceKey
        }
        if !list.contains(where: { $0.key == "sinzar" }) {
            list.append(AdminSourceOption(key: "sinzar", label: "Sinzar 影视"))
        }
        if !list.contains(where: { $0.key == "live:builtin" }) {
            list.append(AdminSourceOption(key: "live:builtin", label: "直播 · 内置直播"))
        }
        for ls in loadLiveSources().sorted(by: { $0.sort < $1.sort }) {
            let key = "live:\(ls.id)"
            if !list.contains(where: { $0.key == key }) {
                list.append(AdminSourceOption(key: key, label: "直播 · \(ls.name)"))
            }
        }
        return list
    }

    /// 后台暂不识别 sinzar 这个内置 key，这里用一条隐藏的自定义源配置把
    /// sinzar 的显示名称、启用状态和 JS 覆盖同步到 config.php，前端 App 读取后隐藏该条目并应用设置。
    private func syncSinzarMetaToServer(name: String, enabled: Bool, player: String) async -> Bool {
        var payload: [String: Any] = ["name": name, "enabled": enabled, "player": player]
        if let ov = loadLocalBuiltinOverrides()["sinzar"] {
            payload["override"] = [
                "mode": ov.mode, "name": ov.name, "api": ov.api, "ext": ov.ext,
                "type": ov.type, "searchable": ov.searchable
            ]
        }
        let ext = (try? JSONSerialization.data(withJSONObject: payload))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let key = AdminNoticeMarker.sinzarMetaKey
        let existing = (state?.customSources ?? []).first(where: { $0.key == key })
        return await saveSource(id: existing?.id, name: "Sinzar 配置", key: key, api: "https://drpy.local/meta",
                                ext: ext, type: 1, searchable: false, enabled: true, duration: "", renew: "")
    }

    func loadGiftCards() -> [AdminGiftCard] {
        if let list = state?.giftCards { return list }
        return []
    }

    func saveGiftCards(_ cards: [AdminGiftCard]) async -> Bool {
        let payload = cards.map { card -> [String: Any] in
            var d: [String: Any] = ["code": card.code, "days": card.days]
            if let e = card.expiresAt, !e.isEmpty { d["expiresAt"] = e }
            if let n = card.note, !n.isEmpty { d["note"] = n }
            return d
        }
        return await perform("save_gift_cards", extra: ["cards": payload])
    }

    func deleteGiftCard(code: String) async -> Bool {
        return await perform("delete_gift_card", extra: ["code": code])
    }

    func loadLiveSources() -> [AdminLiveSource] {
        if let list = state?.liveSources { return list }
        return []
    }

    func saveLiveSources(_ sources: [AdminLiveSource]) async -> Bool {
        let payload = sources.sorted { $0.sort < $1.sort }.map { src -> [String: Any] in
            [
                "id": src.id, "name": src.name, "group": src.group, "url": src.url, "logo": src.logo,
                "sort": src.sort, "enabled": src.enabled, "visibleDefault": src.visibleDefault,
                "visibleVIP": src.visibleVIP, "note": src.note,
                "createdAt": src.createdAt, "updatedAt": src.updatedAt
            ]
        }
        return await perform("save_live_sources", extra: ["sources": payload])
    }

    func saveBuiltin(_ items: [BuiltinSource]) async -> Bool {
        let defaults = UserDefaults.standard
        var hasSinzar = false
        var sinzarName = "Sinzar 影视"
        var sinzarEnabled = true
        var sinzarPlayer = "auto"
        if let sinzar = items.first(where: { $0.key == "sinzar" }) {
            hasSinzar = true
            sinzarEnabled = sinzar.enabled
            sinzarPlayer = sinzar.playerMode
            defaults.set(sinzar.enabled, forKey: localSinzarEnabledKey)
            defaults.set(sinzarPlayer, forKey: localSinzarPlayerKey)
            let n = sinzar.name.trimmingCharacters(in: .whitespacesAndNewlines)
            sinzarName = n.isEmpty ? "Sinzar 影视" : n
            defaults.set(sinzarName, forKey: localSinzarNameKey)
        }
        let serverKeys = Set((state?.builtin ?? []).map { $0.key })
        var dict: [String: Any] = [:]
        for item in items where serverKeys.contains(item.key) {
            dict[item.key] = ["name": item.name, "enabled": item.enabled, "player": item.playerMode]
        }
        // 本地内置源（如 sinzar）后台没有这个 key，不发给后台，避免「未知的内置源」
        if dict.isEmpty {
            if hasSinzar {
                let metaOK = await syncSinzarMetaToServer(name: sinzarName, enabled: sinzarEnabled, player: sinzarPlayer)
                if !metaOK { return false }
            }
            errorText = nil
            showToast("已保存")
            touchStateForRefresh()
            return true
        }
        var builtinOK = await perform("save_builtin", extra: ["builtin": dict])
        if !builtinOK {
            // 兜底：万一后台仍拒绝未知 key，去掉本地 key 后重试
            let localKeys = Set(items.map { $0.key }).subtracting(serverKeys)
            if !localKeys.isEmpty {
                let filtered = dict.filter { !localKeys.contains($0.key) }
                if filtered.isEmpty {
                    builtinOK = true
                } else {
                    errorText = nil
                    builtinOK = await perform("save_builtin", extra: ["builtin": filtered])
                }
            }
        }
        if !builtinOK { return false }
        if hasSinzar {
            let metaOK = await syncSinzarMetaToServer(name: sinzarName, enabled: sinzarEnabled, player: sinzarPlayer)
            if !metaOK { return false }
        }
        return true
    }

    func saveSource(id: String?, name: String, key: String, api: String, ext: String, type: Int,
                    searchable: Bool, enabled: Bool, duration: String, renew: String, player: String = "auto") async -> Bool {
        var normalizedApi = api.trimmingCharacters(in: .whitespacesAndNewlines)
        var normalizedExt = ext.trimmingCharacters(in: .whitespacesAndNewlines)
        if type == 2 {
            if normalizedExt.isEmpty && !normalizedApi.isEmpty {
                normalizedExt = normalizedApi
                normalizedApi = "https://drpy.local/rule.js"
            }
            if normalizedApi.isEmpty && !normalizedExt.isEmpty {
                normalizedApi = "https://drpy.local/rule.js"
            }
        }
        var extra: [String: Any] = [
            "name": name, "key": key, "api": normalizedApi, "ext": normalizedExt, "type": type,
            "searchable": searchable, "enabled": enabled, "player": player,
            "duration": duration, "renew": renew
        ]
        if let id, !id.isEmpty {
            extra["id"] = id
            let ok = await perform("update_source", extra: extra)
            if ok { return true }
            let err = (errorText ?? "").lowercased()
            // 某些历史记录被后台当成内置源而拒绝更新，改用新增方式保存同一自定义源
            if err.contains("未知的内置源") {
                extra.removeValue(forKey: "id")
                errorText = nil
                return await perform("add_source", extra: extra)
            }
            return false
        }
        return await perform("add_source", extra: extra)
    }

    func saveBuiltinOverride(key: String, doAction: String, mode: String, name: String, api: String, ext: String, type: Int, searchable: Bool) async -> Bool {
        let serverKeys = Set((state?.builtin ?? []).map { $0.key })
        if !serverKeys.contains(key) {
            var overrides = loadLocalBuiltinOverrides()
            if doAction == "reset" || mode == "default" {
                overrides.removeValue(forKey: key)
            } else if doAction == "restore" {
                // 本地没有历史版本栈，恢复操作保持当前本地覆盖不变
                if overrides[key] == nil {
                    overrides[key] = LocalBuiltinOverride(mode: mode, name: name, api: api, ext: ext, type: type, searchable: searchable)
                }
            } else {
                overrides[key] = LocalBuiltinOverride(mode: mode, name: name, api: api, ext: ext, type: type, searchable: searchable)
            }
            saveLocalBuiltinOverrides(overrides)
            if key == "sinzar" {
                let defaults = UserDefaults.standard
                let savedName = (defaults.string(forKey: localSinzarNameKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let effectiveName = trimmedName.isEmpty ? (savedName.isEmpty ? "Sinzar 影视" : savedName) : trimmedName
                let enabled = defaults.object(forKey: localSinzarEnabledKey) == nil ? true : defaults.bool(forKey: localSinzarEnabledKey)
                let player = defaults.string(forKey: localSinzarPlayerKey) ?? "auto"
                if !(await syncSinzarMetaToServer(name: effectiveName, enabled: enabled, player: player)) { return false }
            }
            errorText = nil
            showToast("已保存到本机内置源")
            touchStateForRefresh()
            return true
        }
        let ok = await perform("save_builtin_override", extra: [
            "key": key,
            "do": doAction,
            "mode": mode,
            "name": name,
            "api": api,
            "ext": ext,
            "type": type,
            "searchable": searchable
        ])
        if ok { return true }
        if let err = errorText, err.contains("未知的内置源") {
            // 后台升级/删减内置源时，避免编辑保存直接报错：退化为本机覆盖
            var overrides = loadLocalBuiltinOverrides()
            if doAction == "reset" || mode == "default" {
                overrides.removeValue(forKey: key)
            } else {
                overrides[key] = LocalBuiltinOverride(mode: mode, name: name, api: api, ext: ext, type: type, searchable: searchable)
            }
            saveLocalBuiltinOverrides(overrides)
            if key == "sinzar" {
                let defaults = UserDefaults.standard
                let savedName = (defaults.string(forKey: localSinzarNameKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let effectiveName = trimmedName.isEmpty ? (savedName.isEmpty ? "Sinzar 影视" : savedName) : trimmedName
                let enabled = defaults.object(forKey: localSinzarEnabledKey) == nil ? true : defaults.bool(forKey: localSinzarEnabledKey)
                let player = defaults.string(forKey: localSinzarPlayerKey) ?? "auto"
                if !(await syncSinzarMetaToServer(name: effectiveName, enabled: enabled, player: player)) { return false }
            }
            errorText = nil
            showToast("已保存到本机内置源")
            touchStateForRefresh()
            return true
        }
        return false
    }

    func deleteSource(id: String) async -> Bool {
        return await perform("delete_source", extra: ["id": id])
    }

    func saveUser(id: String, name: String, nickname: String, bio: String, permissions: AdminPermissions,
                    disabledSources: [String], blocked: Bool, vipEnabled: Bool = true,
                    vipManualUntil: String? = nil, longTermGrants: Bool = false, sourcesConfigured: Bool = true) async -> Bool {
        var payload: [String: Any] = [
            "id": id,
            "name": name,
            "nickname": nickname,
            "bio": bio,
            "permissions": [
                "toggleSources": permissions.toggleSources,
                "addSources": permissions.addSources,
                "editSources": permissions.editSources,
                "deleteSources": permissions.deleteSources,
                "copyMovieLink": permissions.copyMovieLink
            ],
            "disabledSources": disabledSources,
            "blocked": blocked,
            "vipEnabled": vipEnabled,
            "longTermGrants": longTermGrants,
            "sourcesConfigured": sourcesConfigured
        ]
        if let v = vipManualUntil, !v.isEmpty { payload["vipManualUntil"] = v } else { payload["vipManualUntil"] = NSNull() }
        return await perform("save_user", extra: payload)
    }

    func toggleBlock(user: AdminUser) async -> Bool {
        return await perform("toggle_block", extra: ["id": user.id, "blocked": !user.blocked])
    }

    func deleteUser(id: String) async -> Bool {
        return await perform("delete_user", extra: ["id": id])
    }

    func fetchSupportConversations() async -> [AdminSupportConversation] {
        do {
            let resp = try await AdminAPI.shared.call(action: "support_list")
            if resp.ok { return resp.conversations ?? [] }
            errorText = resp.error?.isEmpty == false ? resp.error : "读取客服消息失败"
        } catch {
            errorText = error.localizedDescription
        }
        return []
    }

    func replySupport(deviceId: String, text: String) async -> Bool {
        return await perform("support_reply", extra: ["deviceId": deviceId, "text": text])
    }

    func markSupportRead(deviceId: String) async -> Bool {
        return await perform("support_mark_read", extra: ["deviceId": deviceId])
    }

    func closeSupportConversation(deviceId: String) async -> Bool {
        return await perform("support_close_conversation", extra: ["deviceId": deviceId])
    }

    func deleteSupportConversation(deviceId: String) async -> Bool {
        return await perform("support_delete_conversation", extra: ["deviceId": deviceId])
    }

    func sendMessageToUser(deviceId: String, text: String) async -> Bool {
        return await perform("admin_send_message", extra: ["deviceId": deviceId, "text": text])
    }

    func recallSupportMessage(id: String) async -> Bool {
        return await perform("support_recall_message", extra: ["id": id])
    }

    func deleteSupportMessage(id: String) async -> Bool {
        return await perform("support_delete_message", extra: ["id": id])
    }

    func uploadAvatar(_ data: Data, mime: String) async -> Bool {
        isLoading = true
        errorText = nil
        do {
            let ext: String
            if mime.contains("png") { ext = "png" }
            else if mime.contains("gif") { ext = "gif" }
            else if mime.contains("webp") { ext = "webp" }
            else { ext = "jpg" }
            let resp = try await AdminAPI.shared.uploadAvatar(data: data, filename: "avatar.\(ext)", mime: mime)
            if resp.ok {
                if let st = resp.state { state = st }
                if let msg = resp.msg, !msg.isEmpty { showToast(msg) }
                isLoading = false
                return true
            } else {
                errorText = resp.error?.isEmpty == false ? resp.error : "头像上传失败"
            }
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
        return false
    }

    func resetAvatar() async -> Bool {
        return await perform("reset_avatar")
    }

    func changePassword(currentPassword: String, newPassword: String) async -> Bool {
        isLoading = true
        errorText = nil
        do {
            let resp = try await AdminAPI.shared.call(action: "change_password", extra: [
                "currentPassword": currentPassword,
                "newPassword": newPassword
            ])
            if resp.ok {
                if let st = resp.state { state = st }
                let savedUser = UserDefaults.standard.string(forKey: savedUserKey) ?? ""
                if !savedUser.isEmpty {
                    UserDefaults.standard.set(newPassword, forKey: savedPassKey)
                }
                if let msg = resp.msg, !msg.isEmpty { showToast(msg) }
                isLoading = false
                return true
            } else {
                errorText = resp.error?.isEmpty == false ? resp.error : (resp.msg ?? "修改失败")
            }
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
        return false
    }

    func addNotice(id: String? = nil, title: String, content: String, official: Bool = false, url: String = "", version: String = "", force: Bool = false,
                   popup: Bool = false, style: String = "classic", icon: String = "", cancelable: Bool = true, showCancel: Bool = true,
                   confirmText: String = "确定", confirmAction: String = "none", confirmValue: String = "",
                   cancelText: String = "取消", cancelAction: String = "none", cancelValue: String = "",
                   popupFrequency: String = "always", popupPeriod: String = "all",
                   morningStart: String = "06:00", morningEnd: String = "12:00",
                   eveningStart: String = "18:00", eveningEnd: String = "23:59") async -> Bool {
        let storedContent = official ? (AdminNoticeMarker.official + content) : content
        var extra: [String: Any] = [
            "title": title,
            "content": storedContent,
            "official": official,
            "isOfficial": official,
            "is_official": official,
            "url": url,
            "version": version,
            "force": force,
            "popup": popup,
            "style": style,
            "icon": icon,
            "cancelable": cancelable,
            "showCancel": showCancel,
            "confirmText": confirmText,
            "confirmAction": confirmAction,
            "confirmValue": confirmValue,
            "cancelText": cancelText,
            "cancelAction": cancelAction,
            "cancelValue": cancelValue,
            "popupFrequency": popupFrequency,
            "popupPeriod": popupPeriod,
            "morningStart": morningStart,
            "morningEnd": morningEnd,
            "eveningStart": eveningStart,
            "eveningEnd": eveningEnd
        ]
        if let id, !id.isEmpty {
            extra["id"] = id
            return await perform("update_notice", extra: extra)
        }
        return await perform("add_notice", extra: extra)
    }

    func deleteNotice(id: String) async -> Bool {
        return await perform("delete_notice", extra: ["id": id])
    }

    func toggleNotice(id: String) async -> Bool {
        return await perform("toggle_notice", extra: ["id": id])
    }
}
