import SwiftUI
import UIKit
import PhotosUI

enum AdminPage: String, CaseIterable, Identifiable {
    case dashboard
    case users
    case builtin
    case custom
    case notices
    case giftcards
    case live
    case support
    case neteaseCookie

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "概览"
        case .users: return "用户管理"
        case .builtin: return "内置源管理"
        case .custom: return "自定义源管理"
        case .notices: return "通知管理"
        case .giftcards: return "礼品卡管理"
        case .live: return "直播源管理"
        case .support: return "客服消息"
        case .neteaseCookie: return "网易云 Cookie"
        }
    }

    var subtitle: String {
        switch self {
        case .dashboard: return "系统概况"
        case .users: return "设备列表与权限"
        case .builtin: return "开关与显示名称"
        case .custom: return "新增 / 编辑 / 删除 / 有效期"
        case .notices: return "远程发送通知到前端 App"
        case .giftcards: return "生成礼品卡，前端兑换 VIP 会员"
        case .live: return "新增 / 编辑 / 排序 / 启停 / 权限"
        case .support: return "查看并回复用户联系客服消息"
        case .neteaseCookie: return "音乐页 Cookie 配置"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "chart.bar.fill"
        case .users: return "person.2.fill"
        case .builtin: return "square.stack.3d.up.fill"
        case .custom: return "link"
        case .notices: return "bell.fill"
        case .giftcards: return "gift.fill"
        case .live: return "tv.fill"
        case .support: return "bubble.left.and.bubble.right.fill"
        case .neteaseCookie: return "key.fill"
        }
    }
}

struct AdminRootView: View {
    @EnvironmentObject private var store: AdminStore
    @State private var page: AdminPage = .dashboard
    @State private var drawerOpen = false
    @State private var showAccount = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var showChangePassword = false

    var body: some View {
        ZStack(alignment: .top) {
            AdminTheme.background
            if !store.isLoggedIn {
                if store.bootstrapped {
                    AdminLoginView()
                } else {
                    ProgressView().tint(.white)
                }
            } else {
                mainContent
            }
            if let toast = store.toast {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(AdminTheme.success)
                        Text(toast)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AdminTheme.text)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(red: 40 / 255, green: 40 / 255, blue: 44 / 255).opacity(0.96), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                    .padding(.bottom, 28)
                }
                .transition(.opacity)
                .zIndex(200)
            }
        }
        .sheet(isPresented: $showChangePassword) {
            AdminChangePasswordView()
                .environmentObject(store)
        }
        .task { await store.bootstrap() }
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    _ = await store.uploadAvatar(data, mime: "image/jpeg")
                }
                await MainActor.run { pickerItem = nil }
            }
        }
    }

    private var mainContent: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                topBar
                ScrollView(showsIndicators: false) {
                    Group {
                        switch page {
                        case .dashboard:
                            AdminDashboardPage(onNavigate: { target in
                                withAnimation(.easeInOut(duration: 0.18)) { page = target }
                            })
                        case .users:
                            AdminUsersPage()
                        case .builtin:
                            AdminBuiltinPage()
                        case .custom:
                            AdminCustomPage()
                        case .notices:
                            AdminNoticesPage()
                        case .giftcards:
                            AdminGiftCardsPage()
                        case .live:
                            AdminLiveSourcesPage()
                        case .support:
                            AdminSupportPage()
                        case .neteaseCookie:
                            AdminNeteaseCookiePage()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 60)
                }
            }

            if drawerOpen {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { drawerOpen = false } }
                    .zIndex(60)
                sideDrawer
                    .transition(.move(edge: .leading))
                    .zIndex(70)
            }
        }
        .overlay(alignment: .topTrailing) {
            if showAccount {
                accountPop
                    .padding(.top, 62)
                    .padding(.trailing, 12)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
            }
        }
        .animation(.easeInOut(duration: 0.18), value: drawerOpen)
        .animation(.easeInOut(duration: 0.16), value: showAccount)
    }

    private var trafficLights: some View {
        HStack(spacing: 6) {
            Circle().fill(Color(red: 1.0, green: 95 / 255, blue: 87 / 255)).frame(width: 11, height: 11)
            Circle().fill(Color(red: 254 / 255, green: 188 / 255, blue: 46 / 255)).frame(width: 11, height: 11)
            Circle().fill(Color(red: 40 / 255, green: 200 / 255, blue: 64 / 255)).frame(width: 11, height: 11)
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            trafficLights
                .padding(.trailing, 2)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { drawerOpen = true }
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(AdminTheme.text)
                    .frame(width: 30, height: 28)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(AdminTheme.line, lineWidth: 0.7))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 0) {
                Text(page.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AdminTheme.text)
                    .lineLimit(1)
                Text("Greasy TV 管理端")
                    .font(.system(size: 10))
                    .foregroundStyle(AdminTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)

            Text("设备 \(store.state?.stats.totalUsers ?? 0)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AdminTheme.muted)
                .padding(.horizontal, 9)
                .frame(height: 26)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(AdminTheme.line, lineWidth: 0.7))

            Button {
                Task { await store.logout() }
            } label: {
                Text("退出")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(AdminTheme.text)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                showAccount.toggle()
            } label: {
                AdminAvatarView(urlString: store.state?.avatarUrl ?? "", size: 30, iconSize: 15)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color(red: 34 / 255, green: 34 / 255, blue: 38 / 255).opacity(0.96))
        .overlay(alignment: .bottom) {
            Rectangle().fill(AdminTheme.line).frame(height: 0.8)
        }
    }

    private var accountPop: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 11) {
                AdminAvatarView(urlString: store.state?.avatarUrl ?? "", size: 44, iconSize: 21)
                VStack(alignment: .leading, spacing: 2) {
                    Text("管理员").font(.system(size: 13.5, weight: .bold)).foregroundStyle(AdminTheme.text)
                    Text("admin").font(.system(size: 11)).foregroundStyle(AdminTheme.muted)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                    Text(store.isLoading ? "上传中…" : "添加自定义头像")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(AdminTheme.text)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                if let url = store.state?.avatarUrl, !url.isEmpty {
                    Button {
                        Task { _ = await store.resetAvatar() }
                    } label: {
                        Text("恢复默认")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(AdminTheme.text)
                            .padding(.horizontal, 12)
                            .frame(height: 34)
                            .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            Button {
                showChangePassword = true
                showAccount = false
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "key.fill")
                    Text("修改密码")
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(AdminTheme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            if let err = store.errorText, !err.isEmpty {
                Text(err).font(.system(size: 11)).foregroundStyle(AdminTheme.danger)
            }
        }
        .padding(14)
        .frame(width: 250)
        .background(AdminTheme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.5), radius: 22, y: 10)
    }

    private var sideDrawer: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                trafficLights
                HStack(spacing: 10) {
                    AsyncImage(url: URL(string: "https://ab.tizkornews.top/remote-config/logo-white.png")) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFit()
                        } else {
                            Image(systemName: "play.fill").foregroundStyle(AdminTheme.text)
                        }
                    }
                    .frame(width: 28, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Greasy TV").font(.system(size: 14, weight: .semibold)).foregroundStyle(AdminTheme.text)
                        Text("管理控制台").font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 12)
            .overlay(alignment: .bottom) { Rectangle().fill(AdminTheme.line).frame(height: 0.8) }

            Text("控制台")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(AdminTheme.muted.opacity(0.8))
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 6)

            VStack(spacing: 2) {
                drawerItem(.dashboard)
                drawerItem(.users)
                drawerItem(.builtin)
                drawerItem(.custom)
                drawerItem(.notices)
                drawerItem(.giftcards)
                drawerItem(.live)
                drawerItem(.support)
                drawerItem(.neteaseCookie)
            }
            .padding(.horizontal, 8)
            Spacer()
        }
        .frame(width: 264)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 30 / 255, green: 30 / 255, blue: 34 / 255).opacity(0.98))
        .overlay(alignment: .trailing) { Rectangle().fill(AdminTheme.line).frame(width: 0.8) }
        .ignoresSafeArea(edges: .bottom)
    }

    private func drawerItem(_ item: AdminPage) -> some View {
        let active = page == item
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                page = item
                drawerOpen = false
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 13.5, weight: .medium))
                    .frame(width: 18)
                Text(item.title)
                    .font(.system(size: 13.5, weight: active ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(active ? AdminTheme.text : AdminTheme.muted)
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(
                active ? AdminTheme.accent.opacity(0.82) : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }
}

struct AdminAvatarView: View {
    let urlString: String
    let size: CGFloat
    var iconSize: CGFloat = 20

    var body: some View {
        Group {
            if let url = URL(string: urlString), !urlString.isEmpty {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    private var fallback: some View {
        ZStack {
            LinearGradient(colors: [AdminTheme.accent, Color(red: 0 / 255, green: 96 / 255, blue: 210 / 255)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "person.fill")
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

struct AdminLoginView: View {
    @EnvironmentObject private var store: AdminStore
    @State private var username = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var remember = true
    @State private var submitting = false

    private let fieldBg = Color(red: 12 / 255, green: 8 / 255, blue: 22 / 255).opacity(0.62)
    private let mutedPurple = Color(red: 230 / 255, green: 220 / 255, blue: 248 / 255).opacity(0.62)

    var body: some View {
        ZStack {
            AdminLoginBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        VStack(spacing: 9) {
                            AsyncImage(url: URL(string: "https://ab.tizkornews.top/remote-config/logo-white.png?v=2")) { phase in
                                if let image = phase.image {
                                    image.resizable().scaledToFit()
                                } else {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 25, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                            .frame(width: 56, height: 56)

                            Text("Greasy TV 管理后台")
                                .font(.system(size: 22, weight: .heavy))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                            Text("远程源与设备管理")
                                .font(.system(size: 12.5))
                                .foregroundStyle(mutedPurple)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.bottom, 20)

                        HStack {
                            Text("管理员登录")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color(red: 230 / 255, green: 220 / 255, blue: 248 / 255).opacity(0.55))
                            Spacer(minLength: 0)
                        }
                        .padding(.bottom, 8)

                        if let err = store.errorText, !err.isEmpty {
                            Text(err)
                                .font(.system(size: 13))
                                .foregroundStyle(Color(red: 1.0, green: 168 / 255, blue: 165 / 255))
                                .padding(11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(red: 239 / 255, green: 83 / 255, blue: 80 / 255).opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(Color(red: 239 / 255, green: 83 / 255, blue: 80 / 255).opacity(0.32), lineWidth: 1)
                                )
                                .padding(.bottom, 12)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("管理员账号")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(mutedPurple)
                            TextField("请输入账号", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(size: 15))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .background(fieldBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                                )
                        }
                        .padding(.bottom, 10)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("密码")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(mutedPurple)
                            HStack(spacing: 8) {
                                Group {
                                    if showPassword {
                                        TextField("请输入密码", text: $password)
                                    } else {
                                        SecureField("请输入密码", text: $password)
                                    }
                                }
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(size: 15))
                                .foregroundStyle(.white)
                                Button {
                                    showPassword.toggle()
                                } label: {
                                    Image(systemName: showPassword ? "eye.slash" : "eye")
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(Color(red: 232 / 255, green: 224 / 255, blue: 248 / 255).opacity(0.68))
                                        .frame(width: 32, height: 32)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .background(fieldBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                            )
                        }
                        .padding(.bottom, 12)

                        Button {
                            remember.toggle()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: remember ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 16))
                                    .foregroundStyle(remember ? Color(red: 1.0, green: 107 / 255, blue: 61 / 255) : Color.white.opacity(0.45))
                                Text("保存密码，下次自动登录")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Color(red: 228 / 255, green: 218 / 255, blue: 245 / 255).opacity(0.72))
                                Spacer(minLength: 0)
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 16)

                        Button {
                            submit()
                        } label: {
                            HStack(spacing: 8) {
                                if submitting || store.isLoading { ProgressView().tint(.white) }
                                Text("登录")
                                    .font(.system(size: 15.5, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .tracking(0.5)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(
                                LinearGradient(colors: [Color(red: 1.0, green: 141 / 255, blue: 69 / 255),
                                                        Color(red: 1.0, green: 71 / 255, blue: 56 / 255)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: Capsule()
                            )
                            .shadow(color: Color(red: 1.0, green: 86 / 255, blue: 56 / 255).opacity(0.35), radius: 16, y: 8)
                        }
                        .buttonStyle(.plain)
                        .disabled(submitting || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
                        .opacity((submitting || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty) ? 0.55 : 1)
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 26)
                    .padding(.bottom, 24)
                    .background(
                        ZStack {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .fill(
                                    LinearGradient(colors: [Color(red: 46 / 255, green: 38 / 255, blue: 68 / 255).opacity(0.82),
                                                            Color(red: 24 / 255, green: 19 / 255, blue: 38 / 255).opacity(0.92)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                                )
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .fill(.ultraThinMaterial)
                                .opacity(0.18)
                        }
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.58), radius: 36, y: 24)
                    .frame(maxWidth: 420)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            let u = UserDefaults.standard.string(forKey: "admin.savedUser") ?? ""
            let p = UserDefaults.standard.string(forKey: "admin.savedPass") ?? ""
            if username.isEmpty { username = u }
            if password.isEmpty { password = p }
        }
    }

    private func submit() {
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty, !password.isEmpty else { return }
        submitting = true
        let p = password
        let rem = remember
        Task {
            _ = await store.login(username: u, password: p, remember: rem)
            await MainActor.run { submitting = false }
        }
    }
}

struct AdminLoginBackground: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(red: 11 / 255, green: 6 / 255, blue: 20 / 255)

                Canvas { context, size in
                    var grid = Path()
                    for x in stride(from: 0.0, through: size.width, by: 110.0) {
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    for y in stride(from: 0.0, through: size.height, by: 140.0) {
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(grid, with: .color(.white.opacity(0.025)), lineWidth: 1)
                }

                Circle()
                    .fill(
                        RadialGradient(colors: [Color(red: 122 / 255, green: 60 / 255, blue: 205 / 255).opacity(0.42), .clear],
                                       center: .center, startRadius: 0, endRadius: geo.size.width * 0.62)
                    )
                    .frame(width: geo.size.width * 1.25, height: geo.size.width * 1.25)
                    .offset(x: -geo.size.width * 0.30, y: -geo.size.height * 0.32)

                Circle()
                    .fill(
                        RadialGradient(colors: [Color(red: 255 / 255, green: 86 / 255, blue: 56 / 255).opacity(0.22), .clear],
                                       center: .center, startRadius: 0, endRadius: geo.size.width * 0.56)
                    )
                    .frame(width: geo.size.width * 1.1, height: geo.size.width * 1.1)
                    .offset(x: geo.size.width * 0.36, y: geo.size.height * 0.34)

                LinearGradient(colors: [Color(red: 11 / 255, green: 6 / 255, blue: 22 / 255).opacity(0.30),
                                        Color(red: 5 / 255, green: 3 / 255, blue: 12 / 255).opacity(0.88)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
    }
}

struct AdminChangePasswordView: View {
    @EnvironmentObject private var store: AdminStore
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var newPass = ""
    @State private var confirm = ""
    @State private var saving = false
    @State private var localError = ""

    var body: some View {
        NavigationStack {
            ZStack {
                AdminTheme.background
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("当前密码").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            SecureField("输入当前密码", text: $current).adminField()
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text("新密码（至少 6 位）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            SecureField("输入新密码", text: $newPass).adminField()
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text("确认新密码").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            SecureField("再次输入新密码", text: $confirm).adminField()
                        }
                        let errText = !localError.isEmpty ? localError : (store.errorText ?? "")
                        if !errText.isEmpty {
                            Text(errText).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                        }
                        Button {
                            submit()
                        } label: {
                            HStack {
                                if saving { ProgressView().tint(.white) }
                                Text("保存新密码")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(AdminPrimaryButtonStyle())
                        .disabled(saving || current.isEmpty || newPass.isEmpty || confirm.isEmpty)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("修改管理员密码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(AdminTheme.accent2)
                }
            }
        }
    }

    private func submit() {
        localError = ""
        if newPass.count < 6 {
            localError = "新密码至少需要 6 位"
            return
        }
        if newPass != confirm {
            localError = "两次输入的新密码不一致"
            return
        }
        saving = true
        let cur = current
        let np = newPass
        Task {
            let ok = await store.changePassword(currentPassword: cur, newPassword: np)
            await MainActor.run {
                saving = false
                if ok { dismiss() }
            }
        }
    }
}
