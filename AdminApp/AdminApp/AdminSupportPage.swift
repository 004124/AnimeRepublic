import SwiftUI

struct AdminSupportPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var conversations: [AdminSupportConversation] = []
    @State private var selectedID: String?
    @State private var replyText = ""
    @State private var sending = false
    @State private var loading = false

    private var selected: AdminSupportConversation? {
        conversations.first(where: { $0.deviceId == selectedID })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "客服消息", subtitle: "查看并回复用户联系客服消息", icon: "bubble.left.and.bubble.right.fill")

            if conversations.isEmpty {
                Text(loading ? "正在加载客服消息…" : "还没有用户消息。")
                    .font(.system(size: 12.5)).foregroundStyle(AdminTheme.muted)
                    .frame(maxWidth: .infinity).padding(22)
                    .adminCard()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("会话列表").font(.system(size: 14, weight: .bold)).foregroundStyle(AdminTheme.text)
                    ForEach(conversations) { conv in
                        Button {
                            selectedID = conv.deviceId
                            Task { _ = await store.markSupportRead(deviceId: conv.deviceId); await reload() }
                        } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(conv.nickname?.isEmpty == false ? (conv.nickname ?? "") : (conv.name ?? conv.deviceId))
                                        .font(.system(size: 13.5, weight: .bold)).foregroundStyle(AdminTheme.text)
                                    Text(conv.deviceId).font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted).lineLimit(1)
                                    Text("最近：\(conv.lastAt ?? "")").font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted)
                                }
                                Spacer(minLength: 0)
                                if let unread = conv.unreadAdmin, unread > 0 {
                                    Text("\(unread)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                        .padding(.horizontal, 7).frame(height: 22)
                                        .background(AdminTheme.danger, in: Capsule())
                                }
                            }
                            .padding(11)
                            .background(selectedID == conv.deviceId ? AdminTheme.accent.opacity(0.15) : Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .adminCard()

                if let conv = selected {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("对话 · \(conv.nickname?.isEmpty == false ? (conv.nickname ?? "") : (conv.name ?? conv.deviceId))")
                            .font(.system(size: 14, weight: .bold)).foregroundStyle(AdminTheme.text)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(conv.messages ?? []) { msg in
                                    HStack {
                                        if msg.sender == "admin" { Spacer(minLength: 30) }
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(msg.text).font(.system(size: 13)).foregroundStyle(.white)
                                            Text((msg.sender == "admin" ? "客服" : "用户") + " · " + (msg.createdAt ?? ""))
                                                .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45))
                                        }
                                        .padding(9)
                                        .background(msg.sender == "admin" ? AdminTheme.accent.opacity(0.35) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                        if msg.sender != "admin" { Spacer(minLength: 30) }
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 240)
                        HStack(spacing: 8) {
                            TextField("输入回复内容…", text: $replyText)
                                .adminField()
                            Button {
                                send(to: conv.deviceId)
                            } label: {
                                Text(sending ? "发送中" : "发送")
                            }
                            .buttonStyle(AdminPrimaryButtonStyle())
                            .disabled(sending || replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .adminCard()
                }
            }
            if let err = store.errorText, !err.isEmpty {
                Text(err).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
            }
        }
        .onAppear { Task { await reload() } }
    }

    private func reload() async {
        loading = true
        let list = await store.fetchSupportConversations()
        await MainActor.run {
            conversations = list
            loading = false
        }
    }

    private func send(to deviceId: String) {
        let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        sending = true
        Task {
            let ok = await store.replySupport(deviceId: deviceId, text: text)
            await MainActor.run {
                sending = false
                if ok { replyText = "" }
            }
            if ok { await reload() }
        }
    }
}
