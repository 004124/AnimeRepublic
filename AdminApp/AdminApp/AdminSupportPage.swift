import SwiftUI

struct AdminSupportPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var conversations: [AdminSupportConversation] = []
    @State private var loading = false
    @State private var selectedConversation: AdminSupportConversation?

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
                            selectedConversation = conv
                        } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(conv.nickname?.isEmpty == false ? (conv.nickname ?? "") : (conv.name ?? conv.deviceId))
                                        .font(.system(size: 13.5, weight: .bold)).foregroundStyle(AdminTheme.text)
                                    Text(conv.deviceId).font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted).lineLimit(1)
                                    Text("最近：\(AdminTime.format(conv.lastAt) ?? conv.lastAt ?? "")").font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted)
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
        .fullScreenCover(item: $selectedConversation) { conv in
            NavigationStack {
                AdminSupportChatView(conversation: conv)
                    .environmentObject(store)
            }
        }
        .onChange(of: selectedConversation) { newValue in
            if newValue == nil { Task { await reload() } }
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
    @State private var confirmClose = false
    @State private var confirmDelete = false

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
                                    Text((msg.recalled == true) ? "已撤回一条消息" : msg.text)
                                        .font(.system(size: 13.5))
                                        .italic(msg.recalled == true)
                                        .foregroundStyle((msg.recalled == true) ? Color.white.opacity(0.55) : .white)
                                    Text((msg.sender == "admin" ? "客服" : "用户") + " · " + (AdminTime.format(msg.createdAt) ?? msg.createdAt ?? ""))
                                        .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45))
                                }
                                .padding(10)
                                .background(msg.sender == "admin" ? AdminTheme.accent.opacity(0.38) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .contextMenu {
                                    if msg.sender == "admin" && msg.recalled != true && withinRecallWindow(msg.createdAt) {
                                        Button {
                                            recallMessage(msg)
                                        } label: {
                                            Label("撤回", systemImage: "arrow.uturn.backward")
                                        }
                                    }
                                    Button(role: .destructive) {
                                        deleteMessage(msg)
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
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
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { confirmClose = true } label: { Label("关闭当前会话", systemImage: "xmark.circle") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("删除当前会话", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(AdminTheme.text)
                }
            }
        }
        .confirmationDialog("确定关闭当前会话吗？", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("关闭当前会话", role: .destructive) {
                Task { if await store.closeSupportConversation(deviceId: conversation.deviceId) { dismiss() } }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("关闭后聊天内容会消失。")
        }
        .confirmationDialog("确定删除当前会话吗？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除当前会话", role: .destructive) {
                Task { if await store.deleteSupportConversation(deviceId: conversation.deviceId) { dismiss() } }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后聊天内容会消失。")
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

    private func recallMessage(_ msg: AdminSupportMessage) {
        Task {
            let ok = await store.recallSupportMessage(id: msg.id)
            if ok { await loadMessages() }
        }
    }

    private func deleteMessage(_ msg: AdminSupportMessage) {
        Task {
            let ok = await store.deleteSupportMessage(id: msg.id)
            if ok { await loadMessages() }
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
