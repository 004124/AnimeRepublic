import SwiftUI

struct SupportMessage: Codable, Identifiable, Equatable {
    var id: String
    var deviceId: String?
    var sender: String
    var text: String
    var createdAt: String?
    var readUser: Bool?
    var readAdmin: Bool?
    var recalled: Bool?
}

struct SupportChatView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @Environment(\.dismiss) private var dismiss
    @State private var messages: [SupportMessage] = []
    @State private var input = ""
    @State private var loading = false
    @State private var sending = false
    @State private var errorText = ""
    @State private var lastIDs = Set<String>()
    @State private var chromeToken = UUID().uuidString

    private let endpoint = URL(string: "https://ab.tizkornews.top/remote-config/user_api.php")!

    var body: some View {
        ZStack {
            AnimeBackground()
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    AnimeNavCircleButton(icon: "chevron.left") { dismiss() }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("联系客服"))
                            .font(AnimeFont.s(size: 18, weight: .bold))
                            .foregroundStyle(Color.primary)
                        Text(L("有问题可以直接留言，客服会在这里回复"))
                            .font(AnimeFont.s(size: 11.5))
                            .foregroundStyle(Color.primary.opacity(0.5))
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 10)
                .environment(\.layoutDirection, .leftToRight)

                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 10) {
                            if messages.isEmpty && !loading {
                                VStack(spacing: 8) {
                                    Image(systemName: "bubble.left.and.bubble.right")
                                        .font(.system(size: 34, weight: .light))
                                        .foregroundStyle(Color.primary.opacity(0.28))
                                    Text(L("暂无消息，有问题可以留言给客服"))
                                        .font(AnimeFont.s(size: 13))
                                        .foregroundStyle(Color.primary.opacity(0.5))
                                }
                                .padding(.top, 80)
                            }
                            ForEach(messages) { msg in
                                bubble(msg).id(msg.id)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    .onChange(of: messages.count) { _ in
                        if let last = messages.last?.id {
                            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last, anchor: .bottom) }
                        }
                    }
                }
                .environment(\.layoutDirection, .leftToRight)

                if !errorText.isEmpty {
                    Text(errorText)
                        .font(AnimeFont.s(size: 11.5))
                        .foregroundStyle(AnimeColor.pink)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 4)
                }

                HStack(spacing: 8) {
                    TextField(L("请输入消息内容"), text: $input, axis: .vertical)
                        .lineLimit(1...4)
                        .font(AnimeFont.s(size: 14))
                        .foregroundStyle(Color.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button {
                        send()
                    } label: {
                        if sending {
                            ProgressView().tint(.white).frame(width: 42, height: 42)
                        } else {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(AnimeColor.blue, in: Circle())
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(sending || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 12)
                .background(.ultraThinMaterial.opacity(0.75))
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear { AppChromeState.shared.hideDock(chromeToken) }
        .onDisappear { AppChromeState.shared.showDock(chromeToken) }
        .task { await pollLoop() }
    }

    private func bubble(_ msg: SupportMessage) -> some View {
        let isMe = msg.sender != "admin"
        let recalled = msg.recalled == true
        let canRecall = isMe && !recalled && withinRecallWindow(msg.createdAt)
        return HStack(alignment: .bottom, spacing: 6) {
            if isMe { Spacer(minLength: 40) }
            VStack(alignment: isMe ? .trailing : .leading, spacing: 3) {
                Text(recalled ? L("已撤回一条消息") : msg.text)
                    .font(AnimeFont.s(size: 13.5))
                    .italic(recalled)
                    .foregroundStyle(recalled ? Color.primary.opacity(0.5) : (isMe ? .white : Color.primary))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        recalled ? Color.primary.opacity(0.08) : (isMe ? AnimeColor.blue : Color(uiColor: .secondarySystemGroupedBackground)),
                        in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                    )
                    .contextMenu {
                        if canRecall {
                            Button {
                                recallMessage(msg)
                            } label: {
                                Label(L("撤回"), systemImage: "arrow.uturn.backward")
                            }
                        }
                        Button(role: .destructive) {
                            deleteMessage(msg)
                        } label: {
                            Label(L("删除"), systemImage: "trash")
                        }
                    }
                if let t = msg.createdAt, t.count >= 16 {
                    Text(formatTime(t))
                        .font(AnimeFont.s(size: 9.5))
                        .foregroundStyle(Color.primary.opacity(0.38))
                }
            }
            if !isMe { Spacer(minLength: 40) }
        }
    }

    private func withinRecallWindow(_ iso: String?) -> Bool {
        guard let iso, !iso.isEmpty else { return false }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var d = f.date(from: iso)
        if d == nil {
            f.formatOptions = [.withInternetDateTime]
            d = f.date(from: iso)
        }
        guard let date = d else { return false }
        return Date().timeIntervalSince(date) <= 120
    }

    private func formatTime(_ iso: String) -> String {
        let isoF = ISO8601DateFormatter()
        isoF.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = isoF.date(from: iso)
        if date == nil {
            isoF.formatOptions = [.withInternetDateTime]
            date = isoF.date(from: iso)
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: LangStore.isUg ? "ug" : "zh_CN")
        f.dateFormat = "HH:mm"
        return date.map { f.string(from: $0) } ?? String(iso.prefix(16))
    }

    private func post(_ payload: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(AnimeAPI.ua, forHTTPHeaderField: "User-Agent")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AnimeError.message(L("服务器无响应"))
        }
        return obj
    }

    private func fetchMessages() async {
        do {
            let obj = try await post(["action": "support_list", "deviceId": SubscriptionStore.deviceId])
            if let raw = obj["messages"] as? [[String: Any]],
               let data = try? JSONSerialization.data(withJSONObject: raw),
               let list = try? JSONDecoder().decode([SupportMessage].self, from: data) {
                await MainActor.run {
                    messages = list
                    errorText = ""
                    loading = false
                    store.clearSupportUnread()
                }
            }
        } catch {
            await MainActor.run {
                loading = false
                if messages.isEmpty { errorText = L("网络错误，请稍后重试") }
            }
        }
    }

    private func pollLoop() async {
        await MainActor.run { loading = true }
        await fetchMessages()
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if Task.isCancelled { break }
            await fetchMessages()
        }
    }

    private func recallMessage(_ msg: SupportMessage) {
        Task {
            do {
                let obj = try await post(["action": "support_recall", "deviceId": SubscriptionStore.deviceId, "id": msg.id])
                await MainActor.run {
                    if (obj["ok"] as? Bool) != true { errorText = (obj["error"] as? String) ?? L("撤回失败") }
                    else { errorText = "" }
                }
                await fetchMessages()
            } catch {
                await MainActor.run { errorText = L("网络错误，请稍后重试") }
            }
        }
    }

    private func deleteMessage(_ msg: SupportMessage) {
        Task {
            do {
                let obj = try await post(["action": "support_delete_message", "deviceId": SubscriptionStore.deviceId, "id": msg.id])
                await MainActor.run {
                    if (obj["ok"] as? Bool) != true { errorText = (obj["error"] as? String) ?? L("删除失败") }
                    else { errorText = "" }
                }
                await fetchMessages()
            } catch {
                await MainActor.run { errorText = L("网络错误，请稍后重试") }
            }
        }
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        sending = true
        Task {
            do {
                let obj = try await post(["action": "support_send", "deviceId": SubscriptionStore.deviceId, "text": text])
                await MainActor.run {
                    sending = false
                    if (obj["ok"] as? Bool) == true {
                        input = ""
                        errorText = ""
                    } else {
                        errorText = (obj["error"] as? String) ?? L("发送失败")
                    }
                }
                await fetchMessages()
            } catch {
                await MainActor.run {
                    sending = false
                    errorText = L("网络错误，请稍后重试")
                }
            }
        }
    }
}
