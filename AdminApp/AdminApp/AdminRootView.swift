import SwiftUI
import UIKit
import PhotosUI

enum AdminPage: String, CaseIterable, Identifiable {
    case dashboard
    case users
    case builtin
    case custom
    case notices

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "概览"
        case .users: return "用户管理"
        case .builtin: return "内置源管理"
        case .custom: return "自定义源管理"
        case .notices: return "通知管理"
        }
    }

    var subtitle: String {
        switch self {
        case .dashboard: return "系统概况"
        case .users: return "设备列表与权限"
        case .builtin: return "开关与显示名称"
        case .custom: return "新增 / 编辑 / 删除 / 有效期"
        case .notices: return "远程发送通知到前端 App"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "chart.bar.fill"
        case .users: return "person.2.fill"
        case .builtin: return "square.stack.3d.up.fill"
        case .custom: return "link"
        case .notices: return "bell.fill"
        }
    }
}

struct AdminRootView: View {
    @EnvironmentObject private var store: AdminStore
    @State private var page: AdminPage = .dashboard
    @State private var drawerOpen = false
    @State private var showAccount = false
    @State private var pickerItem: PhotosPickerItem?
    @AppStorage("admin.rtl") private var rtl = false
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
                    Text(toast)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(red: 4 / 255, green: 18 / 255, blue: 10 / 255))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(AdminTheme.accent.opacity(0.95), in: Capsule())
                        .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
                        .padding(.bottom, 28)
                }
                .transition(.opacity)
                .zIndex(200)
            }
        }
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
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

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { drawerOpen = true }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(AdminTheme.text)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AdminTheme.line, lineWidth: 1))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 1) {
                Text(page.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(AdminTheme.text)
                    .lineLimit(1)
                Text("Greasy TV 管理后台")
                    .font(.system(size: 10.5))
                    .foregroundStyle(AdminTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)

            Text("设备 \(store.state?.stats.totalUsers ?? 0)")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(AdminTheme.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.06), in: Capsule())
                .overlay(Capsule().strokeBorder(AdminTheme.line, lineWidth: 1))

            Button {
                Task { await store.logout() }
            } label: {
                Text("退出")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AdminTheme.text)
                    .padding(.horizontal, 11)
                    .frame(height: 34)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                showAccount.toggle()
            } label: {
                AdminAvatarView(urlString: store.state?.avatarUrl ?? "", size: 38, iconSize: 19)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 2))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.black.opacity(0.32))
        .overlay(alignment: .bottom) {
            Rectangle().fill(AdminTheme.line).frame(height: 1)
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
            Button {
                rtl.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left.arrow.right")
                    Text(rtl ? "切换为从左到右" : "切换为 RTL 镜像")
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
        .background(AdminTheme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(AdminTheme.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 22, y: 10)
    }

    private var sideDrawer: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AsyncImage(url: URL(string: "https://ab.tizkornews.top/remote-config/logo-white.png")) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit()
                    } else {
                        Image(systemName: "play.fill").foregroundStyle(.white)
                    }
                }
                .frame(width: 34, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Greasy TV").font(.system(size: 14, weight: .bold)).foregroundStyle(AdminTheme.text)
                    Text("管理控制台").font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.top, 14)
            .padding(.bottom, 14)
            .overlay(alignment: .bottom) { Rectangle().fill(AdminTheme.line).frame(height: 1) }

            VStack(spacing: 4) {
                drawerItem(.dashboard)
                drawerItem(.users)
                drawerItem(.builtin)
                drawerItem(.custom)
                drawerItem(.notices)
            }
            .padding(.horizontal, 10)
            .padding(.top, 12)
            Spacer()
        }
        .frame(width: 250)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 11 / 255, green: 18 / 255, blue: 14 / 255))
        .overlay(alignment: .trailing) { Rectangle().fill(AdminTheme.line).frame(width: 1) }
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
            HStack(spacing: 11) {
                Image(systemName: item.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 20)
                Text(item.title)
                    .font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(active ? AdminTheme.accent2 : Color.white.opacity(0.72))
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(
                active ? AdminTheme.accent.opacity(0.16) : Color.clear,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(active ? AdminTheme.accent.opacity(0.35) : Color.clear, lineWidth: 1)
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
            LinearGradient(colors: [AdminTheme.accent, AdminTheme.accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "person.fill")
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(Color(red: 4 / 255, green: 18 / 255, blue: 10 / 255))
        }
    }
}

struct AdminLoginView: View {
    @EnvironmentObject private var store: AdminStore
    @AppStorage("admin.rtl") private var rtl = false
    @State private var username = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var remember = true
    @State private var submitting = false

    var body: some View {
        ZStack {
            AdminLoginBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        Button {
                            rtl.toggle()
                        } label: {
                            Text("RTL")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.white.opacity(0.8))
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(Color.white.opacity(0.08), in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.bottom, 10)

                    VStack(spacing: 16) {
                        VStack(spacing: 10) {
                            AsyncImage(url: URL(string: "https://ab.tizkornews.top/remote-config/logo-white.png")) { phase in
                                if let image = phase.image {
                                    image.resizable().scaledToFit()
                                } else {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 26, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                            .frame(width: 60, height: 60)

                            VStack(spacing: 4) {
                                Text("Greasy TV 管理后台")
                                    .font(.system(size: 22, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.center)
                                Text("远程源与设备管理")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Color(red: 226 / 255, green: 216 / 255, blue: 245 / 255).opacity(0.62))
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .padding(.bottom, 2)

                        if let err = store.errorText, !err.isEmpty {
                            Text(err)
                                .font(.system(size: 13))
                                .foregroundStyle(Color(red: 1.0, green: 168 / 255, blue: 165 / 255))
                                .padding(11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(AdminTheme.danger.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AdminTheme.danger.opacity(0.32), lineWidth: 1))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("管理员账号")
                                .font(.system(size: 12))
                                .foregroundStyle(Color(red: 232 / 255, green: 224 / 255, blue: 248 / 255).opacity(0.7))
                            TextField("请输入账号", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(size: 15))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .background(Color(red: 12 / 255, green: 8 / 255, blue: 22 / 255).opacity(0.62), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("密码")
                                .font(.system(size: 12))
                                .foregroundStyle(Color(red: 232 / 255, green: 224 / 255, blue: 248 / 255).opacity(0.7))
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
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Color(red: 235 / 255, green: 225 / 255, blue: 250 / 255).opacity(0.68))
                                        .frame(width: 34, height: 34)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .background(Color(red: 12 / 255, green: 8 / 255, blue: 22 / 255).opacity(0.62), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                        }

                        Button {
                            remember.toggle()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: remember ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(remember ? Color(red: 1.0, green: 0.42, blue: 0.24) : Color.white.opacity(0.45))
                                Text("保存密码，下次自动登录")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Color(red: 228 / 255, green: 218 / 255, blue: 245 / 255).opacity(0.74))
                                Spacer(minLength: 0)
                            }
                        }
                        .buttonStyle(.plain)

                        Button {
                            submit()
                        } label: {
                            HStack(spacing: 8) {
                                if submitting || store.isLoading { ProgressView().tint(.white) }
                                Text("登录")
                                    .font(.system(size: 15.5, weight: .heavy))
                                    .foregroundStyle(.white)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(
                                LinearGradient(colors: [Color(red: 1.0, green: 0.55, blue: 0.27), Color(red: 1.0, green: 0.27, blue: 0.22)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: Capsule()
                            )
                            .shadow(color: Color(red: 1.0, green: 0.32, blue: 0.2).opacity(0.38), radius: 16, y: 8)
                        }
                        .buttonStyle(.plain)
                        .disabled(submitting || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
                        .opacity((submitting || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty) ? 0.6 : 1)
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 26)
                    .background(
                        ZStack {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .fill(Color(red: 36 / 255, green: 29 / 255, blue: 56 / 255).opacity(0.72))
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .fill(.ultraThinMaterial)
                                .opacity(0.55)
                        }
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.58), radius: 34, y: 18)
                    .frame(maxWidth: 420)
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 40)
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
    private let posters: [(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, r: Double, c1: Color, c2: Color)] = [
        (0.02, 0.04, 0.26, 0.42, -8, Color(red: 0.45, green: 0.20, blue: 0.70), Color(red: 0.10, green: 0.05, blue: 0.22)),
        (0.31, -0.02, 0.22, 0.36, 6, Color(red: 0.85, green: 0.25, blue: 0.25), Color(red: 0.20, green: 0.05, blue: 0.12)),
        (0.58, 0.06, 0.24, 0.40, -5, Color(red: 0.16, green: 0.38, blue: 0.78), Color(red: 0.05, green: 0.08, blue: 0.24)),
        (0.83, 0.01, 0.26, 0.44, 9, Color(red: 0.58, green: 0.22, blue: 0.65), Color(red: 0.12, green: 0.04, blue: 0.20)),
        (-0.04, 0.48, 0.24, 0.40, 5, Color(red: 0.18, green: 0.48, blue: 0.62), Color(red: 0.04, green: 0.10, blue: 0.20)),
        (0.26, 0.44, 0.25, 0.44, -9, Color(red: 0.72, green: 0.38, blue: 0.18), Color(red: 0.18, green: 0.06, blue: 0.08)),
        (0.56, 0.50, 0.22, 0.38, 7, Color(red: 0.35, green: 0.24, blue: 0.72), Color(red: 0.07, green: 0.04, blue: 0.18)),
        (0.82, 0.52, 0.24, 0.42, -6, Color(red: 0.70, green: 0.24, blue: 0.42), Color(red: 0.16, green: 0.04, blue: 0.14)),
        (0.08, 0.82, 0.28, 0.36, 8, Color(red: 0.28, green: 0.35, blue: 0.72), Color(red: 0.06, green: 0.05, blue: 0.18)),
        (0.42, 0.84, 0.24, 0.34, -4, Color(red: 0.62, green: 0.28, blue: 0.28), Color(red: 0.13, green: 0.04, blue: 0.10)),
        (0.70, 0.82, 0.26, 0.38, 6, Color(red: 0.22, green: 0.46, blue: 0.52), Color(red: 0.04, green: 0.09, blue: 0.16))
    ]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [
                    Color(red: 11 / 255, green: 6 / 255, blue: 22 / 255),
                    Color(red: 26 / 255, green: 14 / 255, blue: 46 / 255),
                    Color(red: 6 / 255, green: 4 / 255, blue: 14 / 255)
                ], startPoint: .topLeading, endPoint: .bottomTrailing)

                ForEach(Array(posters.enumerated()), id: \.offset) { _, p in
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [p.c1.opacity(0.34), p.c2.opacity(0.42)], startPoint: .top, endPoint: .bottom))
                        .overlay(
                            VStack(alignment: .leading, spacing: 4) {
                                Spacer()
                                RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.28)).frame(width: p.w * geo.size.width * 0.55, height: 5)
                                RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.16)).frame(width: p.w * geo.size.width * 0.35, height: 4)
                            }
                            .padding(10)
                        )
                        .frame(width: p.w * geo.size.width, height: p.h * geo.size.height)
                        .rotationEffect(.degrees(p.r))
                        .position(x: p.x * geo.size.width + p.w * geo.size.width / 2,
                                  y: p.y * geo.size.height + p.h * geo.size.height / 2)
                        .opacity(0.55)
                }

                LinearGradient(colors: [
                    Color.black.opacity(0.35),
                    Color(red: 10 / 255, green: 5 / 255, blue: 20 / 255).opacity(0.72),
                    Color.black.opacity(0.62)
                ], startPoint: .top, endPoint: .bottom)

                RadialGradient(colors: [Color(red: 0.48, green: 0.24, blue: 0.80).opacity(0.30), .clear],
                               center: UnitPoint(x: 0.18, y: 0.14), startRadius: 10, endRadius: 420)
                RadialGradient(colors: [Color(red: 1.0, green: 0.34, blue: 0.22).opacity(0.18), .clear],
                               center: UnitPoint(x: 0.84, y: 0.84), startRadius: 10, endRadius: 400)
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
