import SwiftUI

struct AdminSupportPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var conversations: [AdminSupportConversation] = []
    @State private var loading = false

    var body: some View {
        NavigationStack {
            ZStack {
                AdminTheme.background
                ScrollView(showsIndicators: false) {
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
                                    NavigationLink {
                                        AdminSupportChatView(conversation: conv)
                                            .environmentObject(store)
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
                                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(AdminTheme.muted)
                                        }
                                        .padding(11)
                                        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .adminCard()
                        }
                        if let err = store.errorText, !err.isEmpty {
                            Text(err).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 60)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { await reload() }
    }

    private func reload() async {
        loading = true
        let list = await store.fetchSupportConversations()
        await MainActor.run {
            conversations = list
            loading = false
        }
    }
}

struct AdminSupportChatView: View {
    @EnvironmentObject private var store: AdminStore
    @Environment(\.dismiss) private var dismiss
    let conversation: AdminSupportConversation
    @State private var messages: [AdminSupportMessage] = []
    @State private var replyText = ""
    @State private var sending = false
    @State private var loading = false

    var body: some View {
        ZStack {
            AdminTheme.background
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if messages.isEmpty && !loading {
                            Text("还没有消息").font(.system(size: 12.5)).foregroundStyle(AdminTheme.muted)
                                .frame(maxWidth: .infinity).padding(30)
                        }
                        ForEach(messages) { msg in
                            HStack {
                                if msg.sender == "admin" { Spacer(minLength: 36) }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(msg.text).font(.system(size: 13.5)).foregroundStyle(.white)
                                    Text((msg.sender == "admin" ? "客服" : "用户") + " · " + (msg.createdAt ?? ""))
                                        .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45))
                                }
                                .padding(10)
                                .background(msg.sender == "admin" ? AdminTheme.accent.opacity(0.38) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                if msg.sender != "admin" { Spacer(minLength: 36) }
                            }
                        }
                    }
                    .padding(16)
                }
                HStack(spacing: 8) {
                    TextField("输入回复内容…", text: $replyText, axis: .vertical)
                        .lineLimit(1...4)
                        .adminField()
                    Button {
                        send()
                    } label: {
                        if sending { ProgressView().tint(.white).frame(width: 44, height: 40) }
                        else { Text("发送").font(.system(size: 14, weight: .bold)).foregroundStyle(.white).frame(width: 60, height: 40).background(AdminTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous)) }
                    }
                    .buttonStyle(.plain)
                    .disabled(sending || replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color(red: 24 / 255, green: 24 / 255, blue: 28 / 255).opacity(0.97))
            }
        }
        .navigationTitle(conversation.nickname?.isEmpty == false ? (conversation.nickname ?? "回复消息") : (conversation.name ?? "回复消息"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AdminTheme.text)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .task {
            await loadMessages()
            _ = await store.markSupportRead(deviceId: conversation.deviceId)
        }
    }

    private func loadMessages() async {
        loading = true
        let list = await store.fetchSupportConversations()
        await MainActor.run {
            if let c = list.first(where: { $0.deviceId == conversation.deviceId }) {
                messages = c.messages ?? []
            } else {
                messages = conversation.messages ?? []
            }
            loading = false
        }
    }

    private func send() {
        let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        sending = true
        Task {
            let ok = await store.replySupport(deviceId: conversation.deviceId, text: text)
            await MainActor.run {
                sending = false
                if ok { replyText = "" }
            }
            if ok { await loadMessages() }
        }
    }
}
