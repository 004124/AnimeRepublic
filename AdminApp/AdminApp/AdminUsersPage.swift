import SwiftUI
import UIKit

struct AdminUsersPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var search = ""
    @State private var filter = "all"
    @State private var sort = "last"
    @State private var editingUser: AdminUser?
    @State private var blockTarget: AdminUser?

    private var users: [AdminUser] {
        var list = (store.state?.users ?? []).filter { !$0.isDeleted }
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter { u in
                u.id.lowercased().contains(q) || u.name.lowercased().contains(q) || u.version.lowercased().contains(q)
            }
        }
        if filter == "normal" { list = list.filter { !$0.blocked } }
        else if filter == "blocked" { list = list.filter { $0.blocked } }
        if sort == "first" {
            list.sort { ($0.firstSeen ?? "") < ($1.firstSeen ?? "") }
        } else if sort == "name" {
            list.sort { $0.displayName.lowercased() < $1.displayName.lowercased() }
        } else {
            list.sort { ($0.lastSeen ?? "") > ($1.lastSeen ?? "") }
        }
        return list
    }

    var body: some View {
        let stats = store.state?.stats
        VStack(alignment: .leading, spacing: 12) {
            AdminPageHeader(title: "用户管理", subtitle: "共 \(stats?.totalUsers ?? 0) 台设备", icon: "person.2.fill")

            HStack(spacing: 10) {
                AdminMetricCard(value: "\(stats?.totalUsers ?? 0)", label: "全部设备")
                AdminMetricCard(value: "\((stats?.totalUsers ?? 0) - (stats?.blockedUsers ?? 0))", label: "正常设备", color: AdminTheme.accent2)
                AdminMetricCard(value: "\(stats?.blockedUsers ?? 0)", label: "已拉黑", color: AdminTheme.danger, tint: AdminTheme.danger)
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(AdminTheme.muted)
                    TextField("搜索设备 ID / 备注名称 / 版本…", text: $search)
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(AdminTheme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.13), lineWidth: 1))

                HStack(spacing: 8) {
                    chip("全部", value: "all")
                    chip("正常", value: "normal")
                    chip("已拉黑", value: "blocked")
                    Spacer(minLength: 0)
                    Menu {
                        Button("最近访问优先") { sort = "last" }
                        Button("最早注册优先") { sort = "first" }
                        Button("按名称排序") { sort = "name" }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                            Text(sortTitle)
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(AdminTheme.text)
                        .padding(.horizontal, 11)
                        .frame(height: 32)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }

                if users.isEmpty {
                    Text((store.state?.users ?? []).isEmpty ? "暂无设备上报。App 启动并请求配置接口后会自动登记设备 ID。" : "没有匹配的设备")
                        .font(.system(size: 12.5))
                        .foregroundStyle(AdminTheme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(AdminTheme.line, style: StrokeStyle(lineWidth: 1, dash: [4])))
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(users) { user in
                            userCard(user)
                        }
                    }
                }
            }
            .adminCard()
        }
        .sheet(item: $editingUser) { user in
            AdminUserEditView(user: user)
                .environmentObject(store)
        }
        .alert(item: $blockTarget) { user in
            Alert(title: Text(user.blocked ? "解封设备？" : "拉黑设备？"),
                  message: Text(user.blocked ? "解除后该设备可正常使用所有源。" : "拉黑后该设备将无法使用任何源，App 显示已限制使用提示。"),
                  primaryButton: .destructive(Text(user.blocked ? "解封" : "拉黑")) {
                      Task { _ = await store.toggleBlock(user: user) }
                  },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    private func chip(_ title: String, value: String) -> some View {
        let active = filter == value
        return Button {
            filter = value
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? AdminTheme.accent2 : AdminTheme.muted)
                .padding(.horizontal, 13)
                .frame(height: 32)
                .background(active ? AdminTheme.accent.opacity(0.18) : Color.white.opacity(0.06), in: Capsule())
                .overlay(Capsule().strokeBorder(active ? AdminTheme.accent.opacity(0.35) : AdminTheme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var sortTitle: String {
        switch sort {
        case "first": return "最早注册"
        case "name": return "名称"
        default: return "最近访问"
        }
    }

    private func userCard(_ user: AdminUser) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 11) {
                AdminUserAvatar(user: user, size: 42)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(user.displayName)
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(AdminTheme.text)
                            .lineLimit(1)
                        if !user.version.isEmpty { AdminBadge(text: "v\(user.version)", style: .off) }
                        AdminBadge(text: user.blocked ? "已拉黑" : "正常", style: user.blocked ? .danger : .normal)
                    }
                    HStack(spacing: 4) {
                        Text(user.id)
                            .font(.system(size: 11))
                            .foregroundStyle(AdminTheme.muted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button {
                            UIPasteboard.general.string = user.id
                            store.showToast("已复制设备 ID")
                        } label: {
                            Text("复制")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AdminTheme.text.opacity(0.85))
                                .padding(.horizontal, 7)
                                .frame(height: 20)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }

            if !user.bioText.isEmpty {
                Text(user.bioText)
                    .font(.system(size: 12))
                    .foregroundStyle(AdminTheme.text.opacity(0.78))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 14) {
                Label("最近：\(user.relLast ?? user.lastSeenLabel)", systemImage: "clock")
                Label("首次：\(user.firstSeenLabel)", systemImage: "calendar")
            }
            .font(.system(size: 11.5))
            .foregroundStyle(AdminTheme.muted)
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .minimumScaleFactor(0.75)

            HStack(spacing: 6) {
                if user.isVIPActive {
                    AdminBadge(text: "VIP至 \(user.vipExpireLabel ?? "")", style: .warn)
                } else if user.vipExpireRaw != nil {
                    AdminBadge(text: "VIP已过期", style: .off)
                } else {
                    AdminBadge(text: "普通用户", style: .off)
                }
                permissionBadges(user)
                if !user.sourceDisabledKeys.isEmpty {
                    AdminBadge(text: "单独关闭 \(user.sourceDisabledKeys.count) 个源", style: .warn)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                Button {
                    editingUser = user
                } label: {
                    Text("编辑权限")
                }
                .buttonStyle(AdminSmallButtonStyle())

                Button {
                    blockTarget = user
                } label: {
                    Text(user.blocked ? "解封" : "拉黑")
                }
                .buttonStyle(AdminSmallButtonStyle(
                    color: user.blocked ? AdminTheme.accent.opacity(0.18) : AdminTheme.danger,
                    textColor: user.blocked ? AdminTheme.accent2 : .white
                ))
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .background(user.blocked ? AdminTheme.danger.opacity(0.08) : Color.white.opacity(0.035),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(user.blocked ? AdminTheme.danger.opacity(0.25) : Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func permissionBadges(_ user: AdminUser) -> some View {
        let p = user.permissions
        if p.toggleSources { AdminBadge(text: "开关源", style: .off) }
        if p.addSources { AdminBadge(text: "新增源", style: .off) }
        if p.editSources { AdminBadge(text: "编辑源", style: .off) }
        if p.deleteSources { AdminBadge(text: "删除源", style: .off) }
        if user.effectiveCopyMovieLink { AdminBadge(text: "复制影片", style: .off) }
        if !p.toggleSources && !p.addSources && !p.editSources && !p.deleteSources && !user.effectiveCopyMovieLink {
            AdminBadge(text: "无权限", style: .off)
        }
    }
}

struct AdminUserEditView: View {
    @EnvironmentObject private var store: AdminStore
    @Environment(\.dismiss) private var dismiss
    let user: AdminUser

    @State private var name: String
    @State private var nickname: String
    @State private var bio: String
    @State private var blocked: Bool
    @State private var permissions: AdminPermissions
    @State private var disabled: Set<String>
    @State private var sourcesInitialized = false
    @State private var vipEnabled: Bool
    @State private var vipExpireDate: Date
    @State private var longTermGrants: Bool
    @State private var originalVipDate: Date
    @State private var initialVipEnabled: Bool
    @State private var saving = false
    @State private var confirmDelete = false
    @State private var adminMessage = ""
    @State private var sendingMessage = false

    init(user: AdminUser) {
        self.user = user
        _name = State(initialValue: user.name)
        _nickname = State(initialValue: user.nickname ?? "")
        _bio = State(initialValue: user.bio ?? "")
        _blocked = State(initialValue: user.blocked)
        var initialPermissions = user.permissions
        if !user.effectiveCopyMovieLink { initialPermissions.copyMovieLink = false }
        _permissions = State(initialValue: initialPermissions)
        _disabled = State(initialValue: Set(user.sourceDisabledKeys))
        _vipEnabled = State(initialValue: user.isVIPActive || user.vipExpireRaw != nil)
        let initDate = user.vipExpireDate ?? user.vipUntil.flatMap { ISO8601DateFormatter().date(from: $0) } ?? Date().addingTimeInterval(30 * 24 * 3600)
        _vipExpireDate = State(initialValue: initDate)
        _originalVipDate = State(initialValue: initDate)
        _initialVipEnabled = State(initialValue: user.isVIPActive || user.vipExpireRaw != nil)
        _longTermGrants = State(initialValue: (user.longTermGrants ?? false) || user.disabledSources.contains(AdminUserMeta.longTermGrantsMarker))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AdminTheme.background
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 11) {
                                AdminUserAvatar(user: user, size: 42, forceBlocked: blocked)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(user.displayName).font(.system(size: 15, weight: .bold)).foregroundStyle(AdminTheme.text)
                                    Text(user.id).font(.system(size: 11)).foregroundStyle(AdminTheme.muted).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                            }
                            HStack(spacing: 14) {
                                Label("首次：\(user.firstSeenLabel)", systemImage: "calendar")
                                Label("最近：\(user.relLast ?? user.lastSeenLabel)", systemImage: "clock")
                            }
                            .font(.system(size: 11.5))
                            .foregroundStyle(AdminTheme.muted)
                        }
                        .adminCard(padding: 14, corner: 16)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("用户昵称（App 我的页面显示）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            TextField("用户自定义昵称", text: $nickname).adminField()
                            Text("用户简介（App 我的页面显示）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            TextField("用户自定义简介", text: $bio).adminField()
                            Text("后台备注名称").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            TextField("例如：测试机 / 张三", text: $name).adminField()
                        }

                        Toggle(isOn: $blocked) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("拉黑该设备").font(.system(size: 14, weight: .bold)).foregroundStyle(AdminTheme.text)
                                Text("拉黑后 App 配置接口不再下发任何源，App 显示已限制使用提示")
                                    .font(.system(size: 11)).foregroundStyle(AdminTheme.muted)
                            }
                        }
                        .tint(AdminTheme.accent)
                        .adminCard(padding: 12, corner: 14)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("用户权限").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                checkRow("开启/关闭源", isOn: $permissions.toggleSources)
                                checkRow("新增源", isOn: $permissions.addSources)
                                checkRow("编辑源", isOn: $permissions.editSources)
                                checkRow("删除源", isOn: $permissions.deleteSources)
                                checkRow("复制影片链接", isOn: $permissions.copyMovieLink)
                            }
                        }
                        .adminCard(padding: 14, corner: 16)

                        VStack(alignment: .leading, spacing: 8) {
                            Toggle(isOn: $vipEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("VIP 会员").font(.system(size: 14, weight: .bold)).foregroundStyle(AdminTheme.text)
                                    Text("开启后前端显示高亮皇冠和会员到期时间")
                                        .font(.system(size: 11)).foregroundStyle(AdminTheme.muted)
                                }
                            }
                            .tint(AdminTheme.accent)
                            if vipEnabled {
                                DatePicker("会员到期时间", selection: $vipExpireDate, displayedComponents: [.date, .hourAndMinute])
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(AdminTheme.text)
                                Text("到期后前端自动变回灰色皇冠并显示普通用户")
                                    .font(.system(size: 11)).foregroundStyle(AdminTheme.muted)
                            }
                            Toggle(isOn: $longTermGrants) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("单独授权长期有效").font(.system(size: 13, weight: .semibold)).foregroundStyle(AdminTheme.text)
                                    Text("开启后会员到期仍保留下方单独开启的源；关闭则到期只保留默认源")
                                        .font(.system(size: 11)).foregroundStyle(AdminTheme.muted)
                                }
                            }
                            .tint(AdminTheme.accent)
                        }
                        .adminCard(padding: 14, corner: 16)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("给该用户发送消息")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(AdminTheme.text)
                            Text("发送后显示在用户端「我的 → 联系客服」聊天中，并出现未读红点")
                                .font(.system(size: 11))
                                .foregroundStyle(AdminTheme.muted)
                            TextField("输入要发送给用户的消息…", text: $adminMessage, axis: .vertical)
                                .lineLimit(2...5)
                                .adminField()
                            Button {
                                sendAdminMessage()
                            } label: {
                                HStack(spacing: 6) {
                                    if sendingMessage { ProgressView().tint(.white) }
                                    Image(systemName: "paperplane.fill")
                                    Text(sendingMessage ? "发送中…" : "发送消息给用户")
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(AdminPrimaryButtonStyle())
                            .disabled(sendingMessage || adminMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .adminCard(padding: 14, corner: 16)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("单独开启/关闭该用户的源（勾选=开启；默认只开启 Greasy TV）")
                                .font(.system(size: 12))
                                .foregroundStyle(AdminTheme.muted)
                            let options = store.mergedAllSources
                            if options.isEmpty {
                                Text("暂无可用源").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            } else {
                                ForEach(options) { opt in
                                    let isOn = !disabled.contains(opt.key)
                                    Button {
                                        if isOn { disabled.insert(opt.key) } else { disabled.remove(opt.key) }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: isOn ? "checkmark.square.fill" : "square")
                                                .foregroundStyle(isOn ? AdminTheme.accent2 : AdminTheme.muted)
                                            Text(opt.label).font(.system(size: 13)).foregroundStyle(AdminTheme.text)
                                            if opt.key == "comiccity" {
                                                AdminBadge(text: "默认源", style: .off)
                                            }
                                            Spacer(minLength: 0)
                                        }
                                        .padding(.vertical, 4)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .adminCard(padding: 14, corner: 16)

                        Button {
                            save()
                        } label: {
                            HStack {
                                if saving { ProgressView().tint(.white) }
                                Text("保存用户设置")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(AdminPrimaryButtonStyle())
                        .disabled(saving)

                        Button {
                            confirmDelete = true
                        } label: {
                            Text("删除用户记录")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(height: 34)
                                .padding(.horizontal, 14)
                                .background(AdminTheme.danger, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        if let err = store.errorText, !err.isEmpty {
                            Text(err).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("编辑用户")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: vipEnabled) { newValue in
                if newValue { disabled = [] }
            }
            .onAppear {
                if !sourcesInitialized {
                    sourcesInitialized = true
                    if vipEnabled && !user.hasConfiguredSources {
                        disabled = []
                    } else if !user.hasConfiguredSources {
                        let all = Set(store.mergedAllSources.map { $0.key })
                        disabled = all.subtracting(["comiccity", "live:builtin"])
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(AdminTheme.accent2)
                }
            }
            .alert(isPresented: $confirmDelete) {
                Alert(title: Text("删除设备用户？"),
                      message: Text("删除后该设备前端将不展示任何源。"),
                      primaryButton: .destructive(Text("删除")) {
                          Task {
                              if await store.deleteUser(id: user.id) { dismiss() }
                          }
                      },
                      secondaryButton: .cancel(Text("取消")))
            }
        }
    }

    private func checkRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isOn.wrappedValue ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isOn.wrappedValue ? AdminTheme.accent2 : AdminTheme.muted)
                Text(title).font(.system(size: 13)).foregroundStyle(AdminTheme.text)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func sendAdminMessage() {
        let text = adminMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        sendingMessage = true
        Task {
            let ok = await store.sendMessageToUser(deviceId: user.id, text: text)
            await MainActor.run {
                sendingMessage = false
                if ok { adminMessage = "" }
            }
        }
    }

    private func save() {
        saving = true
        let allKeys = store.mergedAllSources.map { $0.key }
        var payloadDisabled = allKeys.filter { disabled.contains($0) }
        if !permissions.copyMovieLink {
            payloadDisabled.append(AdminUserMeta.copyMovieOffMarker)
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let dateChanged = abs(vipExpireDate.timeIntervalSince(originalVipDate)) > 1
        let shouldSendManual = vipEnabled && (user.vipExpireRaw != nil || dateChanged || !initialVipEnabled)
        let manualUntil: String? = shouldSendManual ? iso.string(from: vipExpireDate) : nil
        Task {
            let ok = await store.saveUser(id: user.id, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                          nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines),
                                          bio: bio.trimmingCharacters(in: .whitespacesAndNewlines),
                                          permissions: permissions, disabledSources: payloadDisabled, blocked: blocked,
                                          vipEnabled: vipEnabled, vipManualUntil: manualUntil,
                                          longTermGrants: longTermGrants, sourcesConfigured: true)
            await MainActor.run {
                saving = false
                if ok { dismiss() }
            }
        }
    }

}


struct AdminUserAvatar: View {
    let user: AdminUser
    let size: CGFloat
    var forceBlocked: Bool? = nil

    var body: some View {
        let blocked = forceBlocked ?? user.blocked
        Group {
            if let urlStr = user.avatarUrl, !urlStr.isEmpty, let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        fallback(blocked)
                    }
                }
            } else {
                fallback(blocked)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func fallback(_ blocked: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(blocked ? AdminTheme.danger.opacity(0.15) : AdminTheme.accent.opacity(0.18))
            Text(user.initial)
                .font(.system(size: size * 0.4, weight: .heavy))
                .foregroundStyle(blocked ? AdminTheme.danger : AdminTheme.accent2)
        }
    }
}
