import SwiftUI

struct AdminPageHeader: View {
    let title: String
    let subtitle: String
    let icon: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(AdminTheme.accent2)
            Text(title)
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(AdminTheme.text)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(AdminTheme.muted)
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
        VStack(alignment: .leading, spacing: 6) {
            Text(value)
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(AdminTheme.muted)
            if !hint.isEmpty {
                Text(hint)
                    .font(.system(size: 10.5))
                    .foregroundStyle(AdminTheme.muted.opacity(0.75))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .padding(15)
        .background(
            LinearGradient(colors: [Color.white.opacity(0.045), Color.white.opacity(0.012)], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .background(AdminTheme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(alignment: .topTrailing) {
            Circle().fill(tint.opacity(0.14)).frame(width: 64, height: 64).blur(radius: 8).offset(x: 14, y: -14)
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(AdminTheme.line, lineWidth: 1))
        .clipped()
    }
}

struct AdminDashboardPage: View {
    @EnvironmentObject private var store: AdminStore
    var onNavigate: (AdminPage) -> Void

    var body: some View {
        let stats = store.state?.stats
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "概览", subtitle: "系统概况", icon: "chart.bar.fill")

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                AdminMetricCard(value: "\(stats?.totalUsers ?? 0)", label: "注册设备总数", hint: "按安装设备 ID 统计")
                AdminMetricCard(value: "\(stats?.blockedUsers ?? 0)", label: "已拉黑设备", hint: "被拉黑后无法使用任何源", color: Color(red: 1.0, green: 138 / 255, blue: 128 / 255), tint: AdminTheme.danger)
                AdminMetricCard(value: "\(stats?.active24h ?? 0)", label: "24 小时内活跃", hint: "最近一次请求配置的设备", color: AdminTheme.accent2)
                AdminMetricCard(value: "\((stats?.builtinEnabled ?? 0) + (stats?.customEnabled ?? 0))", label: "当前可用源", hint: "内置 \(stats?.builtinEnabled ?? 0) · 自定义 \(stats?.customEnabled ?? 0)")
            }

            VStack(spacing: 10) {
                quickLink(page: .users, title: "用户管理", desc: "查看设备、搜索、过滤、权限与拉黑")
                quickLink(page: .builtin, title: "内置源管理", desc: "开关内置源、修改显示名称")
                quickLink(page: .custom, title: "自定义源管理", desc: "新增、编辑、删除与有效期")
            }
        }
    }

    private func quickLink(page: AdminPage, title: String, desc: String) -> some View {
        Button {
            onNavigate(page)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous).fill(AdminTheme.accent.opacity(0.13))
                    Image(systemName: page.icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AdminTheme.accent2)
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13.5, weight: .bold)).foregroundStyle(AdminTheme.text)
                    Text(desc).font(.system(size: 11)).foregroundStyle(AdminTheme.muted).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AdminTheme.muted)
            }
            .padding(14)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(AdminTheme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
