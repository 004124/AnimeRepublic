import SwiftUI
import UIKit

final class UserProfileStore: ObservableObject {
    static let shared = UserProfileStore()

    @Published var nickname: String
    @Published var bio: String
    @Published var avatarUrl: String
    @Published var isUploading = false
    @Published var errorText: String?

    private let endpoint = URL(string: "https://ab.tizkornews.top/remote-config/user_api.php")!
    private let nicknameKey = "anime.profileNickname"
    private let bioKey = "anime.profileBio"
    private let avatarKey = "anime.profileAvatarUrl"

    private init() {
        nickname = UserDefaults.standard.string(forKey: nicknameKey) ?? ""
        bio = UserDefaults.standard.string(forKey: bioKey) ?? ""
        avatarUrl = UserDefaults.standard.string(forKey: avatarKey) ?? ""
    }

    var displayNickname: String {
        nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? L("Greasy TV 用户") : nickname
    }

    var displayBio: String {
        bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? L("这个人很懒，什么都没写~") : bio
    }

    private func cache() {
        UserDefaults.standard.set(nickname, forKey: nicknameKey)
        UserDefaults.standard.set(bio, forKey: bioKey)
        UserDefaults.standard.set(avatarUrl, forKey: avatarKey)
    }

    private func applyProfile(_ dict: [String: Any]) {
        if let n = dict["nickname"] as? String {
            nickname = n
            UserDefaults.standard.set(n, forKey: nicknameKey)
        }
        if let b = dict["bio"] as? String {
            bio = b
            UserDefaults.standard.set(b, forKey: bioKey)
        }
        if let a = dict["avatarUrl"] as? String {
            avatarUrl = a
            UserDefaults.standard.set(a, forKey: avatarKey)
        }
    }

    private func postJSON(_ payload: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(AnimeAPI.ua, forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "Profile", code: 1, userInfo: [NSLocalizedDescriptionKey: "服务器无响应"])
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "Profile", code: 2, userInfo: [NSLocalizedDescriptionKey: "数据解析失败"])
        }
        return obj
    }

    func refresh() async {
        do {
            let obj = try await postJSON(["action": "get", "deviceId": SubscriptionStore.deviceId])
            if (obj["ok"] as? Bool) == true, let profile = obj["profile"] as? [String: Any] {
                await MainActor.run {
                    self.applyProfile(profile)
                    self.errorText = nil
                }
            }
        } catch {
            // 离线时使用本地缓存
        }
    }

    func save(nickname newNickname: String, bio newBio: String) async -> Bool {
        let n = String(newNickname.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        let b = String(newBio.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        await MainActor.run {
            self.nickname = n
            self.bio = b
            self.errorText = nil
        }
        do {
            let obj = try await postJSON(["action": "save", "deviceId": SubscriptionStore.deviceId, "nickname": n, "bio": b])
            if (obj["ok"] as? Bool) == true {
                if let profile = obj["profile"] as? [String: Any] {
                    await MainActor.run { self.applyProfile(profile) }
                }
                cache()
                return true
            } else {
                await MainActor.run { self.errorText = (obj["error"] as? String) ?? "保存失败" }
                return false
            }
        } catch {
            await MainActor.run { self.errorText = error.localizedDescription }
            return false
        }
    }

    func uploadAvatar(_ data: Data, mime: String) async -> Bool {
        await MainActor.run {
            self.isUploading = true
            self.errorText = nil
        }
        defer { Task { @MainActor in self.isUploading = false } }
        let boundary = "----GreasyProfile\(Int(Date().timeIntervalSince1970 * 1000))"
        var body = Data()
        func append(_ s: String) { body.append(Data(s.utf8)) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"action\"\r\n\r\n")
        append("upload_avatar\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"deviceId\"\r\n\r\n")
        append("\(SubscriptionStore.deviceId)\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"avatar\"; filename=\"avatar.jpg\"\r\n")
        append("Content-Type: \(mime)\r\n\r\n")
        body.append(data)
        append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue(AnimeAPI.ua, forHTTPHeaderField: "User-Agent")
        request.httpBody = body
        do {
            let (resData, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                await MainActor.run { self.errorText = "头像上传失败" }
                return false
            }
            guard let obj = try JSONSerialization.jsonObject(with: resData) as? [String: Any] else { return false }
            if (obj["ok"] as? Bool) == true, let profile = obj["profile"] as? [String: Any] {
                await MainActor.run { self.applyProfile(profile) }
                cache()
                return true
            } else {
                await MainActor.run { self.errorText = (obj["error"] as? String) ?? "头像上传失败" }
                return false
            }
        } catch {
            await MainActor.run { self.errorText = error.localizedDescription }
            return false
        }
    }
}
