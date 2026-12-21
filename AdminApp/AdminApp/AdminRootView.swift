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
    @State private var username = ""
    @State private var password = ""
    @State private var submitting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ZStack {
                        LinearGradient(colors: [AdminTheme.accent, AdminTheme.accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
                        Text("G").font(.system(size: 28, weight: .heavy)).foregroundStyle(Color(red: 4 / 255, green: 18 / 255, blue: 10 / 255))
                    }
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Greasy TV 管理后台").font(.system(size: 19, weight: .bold)).foregroundStyle(AdminTheme.text)
                        Text("远程源与设备管理").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                    }
                }
                .padding(.bottom, 4)

                if let err = store.errorText, !err.isEmpty {
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundStyle(Color(red: 1.0, green: 168 / 255, blue: 165 / 255))
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AdminTheme.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AdminTheme.danger.opacity(0.32), lineWidth: 1))
                }

                Text("管理员账号").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                TextField("账号", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .adminField()

                Text("密码").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                SecureField("密码", text: $password)
                    .adminField()

                Button {
                    submit()
                } label: {
                    HStack {
                        if submitting || store.isLoading { ProgressView().tint(.white) }
                        Text("登录")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(AdminPrimaryButtonStyle())
                .disabled(username.isEmpty || password.isEmpty || submitting)
                .padding(.top, 4)
            }
            .padding(20)
            .background(AdminTheme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(AdminTheme.line, lineWidth: 1))
            .padding(.horizontal, 20)
            .padding(.top, 70)
        }
    }

    private func submit() {
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty, !password.isEmpty else { return }
        submitting = true
        Task {
            _ = await store.login(username: u, password: password)
            await MainActor.run { submitting = false }
        }
    }
}
