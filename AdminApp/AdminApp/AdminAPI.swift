import Foundation

enum AdminAPIError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        }
    }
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
        config.timeoutIntervalForRequest = 16
        config.timeoutIntervalForResource = 30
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
        do {
            let resp = try await AdminAPI.shared.call(action: "state")
            if resp.ok, let st = resp.state {
                state = st
                isLoggedIn = true
                bootstrapped = true
                return
            }
        } catch {}
        // 尝试使用已保存的账号密码自动登录
        let savedUser = UserDefaults.standard.string(forKey: savedUserKey) ?? ""
        let savedPass = UserDefaults.standard.string(forKey: savedPassKey) ?? ""
        if !savedUser.isEmpty && !savedPass.isEmpty {
            if await login(username: savedUser, password: savedPass, remember: true) {
                bootstrapped = true
                return
            }
        }
        isLoggedIn = false
        bootstrapped = true
    }

    func login(username: String, password: String, remember: Bool = true) async -> Bool {
        isLoading = true
        errorText = nil
        do {
            let resp = try await AdminAPI.shared.call(action: "login", extra: ["username": username, "password": password])
            if resp.ok {
                if remember {
                    UserDefaults.standard.set(username, forKey: savedUserKey)
                    UserDefaults.standard.set(password, forKey: savedPassKey)
                } else {
                    UserDefaults.standard.removeObject(forKey: savedUserKey)
                    UserDefaults.standard.removeObject(forKey: savedPassKey)
                }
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

    private let localSinzarEnabledKey = "admin.localBuiltin.sinzar.enabled"
    private let localSinzarNameKey = "admin.localBuiltin.sinzar.name"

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
        return BuiltinSource(key: "sinzar",
                             name: savedName.isEmpty ? "Sinzar 影视" : savedName,
                             enabled: enabled,
                             defaultCode: AdminStore.localSinzarDefaultCode)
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
        return list
    }

    var mergedAllSources: [AdminSourceOption] {
        var list = state?.allSources ?? []
        if !list.contains(where: { $0.key == "sinzar" }) {
            list.append(AdminSourceOption(key: "sinzar", label: "Sinzar 影视"))
        }
        return list
    }

    func saveBuiltin(_ items: [BuiltinSource]) async -> Bool {
        let defaults = UserDefaults.standard
        if let sinzar = items.first(where: { $0.key == "sinzar" }) {
            defaults.set(sinzar.enabled, forKey: localSinzarEnabledKey)
            let n = sinzar.name.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(n.isEmpty ? "Sinzar 影视" : n, forKey: localSinzarNameKey)
        }
        let serverKeys = Set((state?.builtin ?? []).map { $0.key })
        var dict: [String: Any] = [:]
        for item in items {
            dict[item.key] = ["name": item.name, "enabled": item.enabled]
        }
        let ok = await perform("save_builtin", extra: ["builtin": dict])
        if ok { return true }
        // 若后台校验拒绝新 key（sinzar），回退为仅保存后台已知 key，本地仍保留 Sinzar 设置
        if dict.keys.contains("sinzar") && !serverKeys.contains("sinzar") {
            dict.removeValue(forKey: "sinzar")
            errorText = nil
            return await perform("save_builtin", extra: ["builtin": dict])
        }
        return false
    }

    func saveSource(id: String?, name: String, key: String, api: String, ext: String, type: Int,
                    searchable: Bool, enabled: Bool, duration: String, renew: String) async -> Bool {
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
            "searchable": searchable, "enabled": enabled, "duration": duration, "renew": renew
        ]
        if let id, !id.isEmpty {
            extra["id"] = id
            return await perform("update_source", extra: extra)
        }
        return await perform("add_source", extra: extra)
    }

    func saveBuiltinOverride(key: String, doAction: String, mode: String, name: String, api: String, ext: String, type: Int, searchable: Bool) async -> Bool {
        return await perform("save_builtin_override", extra: [
            "key": key,
            "do": doAction,
            "mode": mode,
            "name": name,
            "api": api,
            "ext": ext,
            "type": type,
            "searchable": searchable
        ])
    }

    func deleteSource(id: String) async -> Bool {
        return await perform("delete_source", extra: ["id": id])
    }

    func saveUser(id: String, name: String, nickname: String, bio: String, permissions: AdminPermissions, disabledSources: [String], blocked: Bool) async -> Bool {
        return await perform("save_user", extra: [
            "id": id,
            "name": name,
            "nickname": nickname,
            "bio": bio,
            "permissions": [
                "toggleSources": permissions.toggleSources,
                "addSources": permissions.addSources,
                "editSources": permissions.editSources,
                "deleteSources": permissions.deleteSources
            ],
            "disabledSources": disabledSources,
            "blocked": blocked
        ])
    }

    func toggleBlock(user: AdminUser) async -> Bool {
        return await perform("toggle_block", extra: ["id": user.id, "blocked": !user.blocked])
    }

    func deleteUser(id: String) async -> Bool {
        return await perform("delete_user", extra: ["id": id])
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

    func addNotice(title: String, content: String) async -> Bool {
        return await perform("add_notice", extra: ["title": title, "content": content])
    }

    func deleteNotice(id: String) async -> Bool {
        return await perform("delete_notice", extra: ["id": id])
    }

    func toggleNotice(id: String) async -> Bool {
        return await perform("toggle_notice", extra: ["id": id])
    }
}
