import SwiftUI

struct AdminPageHeader: View {
    let title: String
    let subtitle: String
    let icon: String

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(AdminTheme.accent.opacity(0.18))
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AdminTheme.accent2)
            }
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(AdminTheme.text)
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(AdminTheme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 2)
    }
}

struct AdminMetricCard: View {
    let value: String
    let label: String
    var hint: String = ""
    var color: Color = AdminTheme.text
    var tint: Color = AdminTheme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AdminTheme.muted)
            Text(value)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !hint.isEmpty {
                Text(hint)
                    .font(.system(size: 10.5))
                    .foregroundStyle(AdminTheme.muted.opacity(0.8))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .padding(14)
        .background(
            LinearGradient(colors: [Color.white.opacity(0.035), Color.white.opacity(0.008)], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .background(AdminTheme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(tint.opacity(0.55))
                .frame(width: 3, height: 26)
                .padding(.top, 12)
                .padding(.trailing, 10)
        }
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }
}

struct AdminDashboardPage: View {
    @EnvironmentObject private var store: AdminStore
    var onNavigate: (AdminPage) -> Void
    @State private var cookieDraft = ""
    @State private var cookieEdited = false

    var body: some View {
        let stats = store.state?.stats
        let builtinEnabled = store.mergedBuiltinSources.filter { $0.enabled }.count
        let builtinTotal = store.mergedBuiltinSources.count
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "概览", subtitle: "系统概况", icon: "chart.bar.fill")

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                AdminMetricCard(value: "\(stats?.totalUsers ?? 0)", label: "注册设备总数", hint: "按安装设备 ID 统计")
                AdminMetricCard(value: "\(stats?.blockedUsers ?? 0)", label: "已拉黑设备", hint: "被拉黑后无法使用任何源", color: AdminTheme.danger, tint: AdminTheme.danger)
                AdminMetricCard(value: "\(stats?.active24h ?? 0)", label: "24 小时内活跃", hint: "最近一次请求配置的设备", color: AdminTheme.accent2)
                AdminMetricCard(value: "\(builtinEnabled + (stats?.customEnabled ?? 0))", label: "当前可用源", hint: "内置 \(builtinEnabled)/\(builtinTotal) · 自定义 \(stats?.customEnabled ?? 0)")
            }

            VStack(spacing: 10) {
                quickLink(page: .users, title: "用户管理", desc: "查看设备、搜索、过滤、权限与拉黑")
                quickLink(page: .builtin, title: "内置源管理", desc: "开关内置源、修改显示名称")
                quickLink(page: .custom, title: "自定义源管理", desc: "新增、编辑、删除与有效期")
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("网易云音乐 Cookie", systemImage: "music.note")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AdminTheme.text)
                    Spacer()
                    if store.isLoading { ProgressView().scaleEffect(0.8) }
                }
                Text("管理员在后台统一配置，前端音乐页自动使用该 Cookie，不再提供前端登录。至少填写 MUSIC_U=...，可附带 __csrf=...。")
                    .font(.system(size: 11))
                    .foregroundStyle(AdminTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                TextEditor(text: Binding(get: { cookieDraft }, set: { cookieDraft = $0; cookieEdited = true }))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(AdminTheme.text)
                    .frame(height: 110)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
                HStack(spacing: 10) {
                    Button("清空") {
                        cookieDraft = ""
                        cookieEdited = true
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AdminTheme.muted)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Color.white.opacity(0.06), in: Capsule())
                    .buttonStyle(.plain)
                    Spacer()
                    Button {
                        Task {
                            if await store.saveNeteaseCookie(cookieDraft.trimmingCharacters(in: .whitespacesAndNewlines)) {
                                cookieEdited = false
                            }
                        }
                    } label: {
                        Text("保存 Cookie")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .frame(height: 34)
                            .background(AdminTheme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isLoading)
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8))
            .onAppear {
                if !cookieEdited { cookieDraft = store.state?.neteaseCookie ?? "" }
            }
            .onChange(of: store.state?.neteaseCookie ?? "") { newValue in
                if !cookieEdited { cookieDraft = newValue }
            }
        }
    }

    private func quickLink(page: AdminPage, title: String, desc: String) -> some View {
        Button {
            onNavigate(page)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(AdminTheme.accent.opacity(0.18))
                    Image(systemName: page.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AdminTheme.accent2)
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(AdminTheme.text)
                    Text(desc).font(.system(size: 11)).foregroundStyle(AdminTheme.muted).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AdminTheme.muted.opacity(0.7))
            }
            .padding(12)
            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}
