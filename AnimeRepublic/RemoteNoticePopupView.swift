import SwiftUI
import UIKit

/// 远程公告启动弹窗，支持 classic / glass / banner / update 四种样式
struct RemoteNoticePopupView: View {
    let notice: RemoteNotice
    let onClose: () -> Void
    @State private var appeared = false

    private var styleKey: String {
        let s = notice.style.lowercased()
        return ["classic", "glass", "banner", "update"].contains(s) ? s : "classic"
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture { onClose() }

            Group {
                switch styleKey {
                case "glass": glassCard
                case "banner": bannerCard
                case "update": updateCard
                default: classicCard
                }
            }
            .scaleEffect(appeared ? 1 : 0.9)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) { appeared = true }
        }
    }

    // MARK: 样式1 经典居中弹窗

    private var classicCard: some View {
        VStack(spacing: 0) {
            ZStack {
                LinearGradient(colors: [Color(red: 1.0, green: 0.42, blue: 0.20),
                                        Color(red: 1.0, green: 0.22, blue: 0.18)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: 8) {
                    Image(systemName: notice.url.isEmpty ? "bell.badge.fill" : "arrow.down.circle.fill")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                    Text(notice.title.isEmpty ? "公告通知" : notice.title)
                        .font(AnimeFont.s(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 22)
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 12) {
                badgeRow
                if !notice.content.isEmpty {
                    ScrollView(showsIndicators: false) {
                        Text(notice.content)
                            .font(AnimeFont.s(size: 14))
                            .foregroundStyle(Color.primary.opacity(0.84))
                            .lineSpacing(5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 220)
                }
                actionButtons(primaryColor: Color(red: 1.0, green: 0.34, blue: 0.18))
            }
            .padding(18)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
        }
        .frame(width: min(UIScreen.main.bounds.width - 48, 360))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
        }
        .shadow(color: .black.opacity(0.5), radius: 28, x: 0, y: 12)
    }

    // MARK: 样式2 玻璃模糊弹窗

    private var glassCard: some View {
        VStack(spacing: 14) {
            HStack {
                Spacer()
                Button { onClose() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
            }
            Image(systemName: notice.url.isEmpty ? "megaphone.fill" : "sparkles")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 68, height: 68)
                .background(
                    LinearGradient(colors: [AnimeColor.blue.opacity(0.9), Color.cyan.opacity(0.7)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: Circle()
                )
                .shadow(color: AnimeColor.blue.opacity(0.5), radius: 16, x: 0, y: 6)
            Text(notice.title.isEmpty ? "公告通知" : notice.title)
                .font(AnimeFont.s(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            badgeRow
            if !notice.content.isEmpty {
                ScrollView(showsIndicators: false) {
                    Text(notice.content)
                        .font(AnimeFont.s(size: 14))
                        .foregroundStyle(.white.opacity(0.82))
                        .lineSpacing(5)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .frame(maxHeight: 200)
            }
            actionButtons(primaryColor: AnimeColor.blue)
        }
        .padding(22)
        .frame(width: min(UIScreen.main.bounds.width - 48, 350))
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.28))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.48), radius: 30, x: 0, y: 14)
    }

    // MARK: 样式3 顶部横幅弹窗

    private var bannerCard: some View {
        VStack {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: notice.url.isEmpty ? "bell.fill" : "arrow.down.circle.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(
                        LinearGradient(colors: [Color(red: 1.0, green: 0.48, blue: 0.20), AnimeColor.blue],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(notice.title.isEmpty ? "公告通知" : notice.title)
                            .font(AnimeFont.s(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        Button { onClose() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 26, height: 26)
                                .background(Color.white.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    badgeRow
                    if !notice.content.isEmpty {
                        Text(notice.content)
                            .font(AnimeFont.s(size: 13))
                            .foregroundStyle(.white.opacity(0.8))
                            .lineSpacing(3)
                            .lineLimit(4)
                    }
                    if !notice.url.isEmpty, let link = URL(string: notice.url) {
                        Button {
                            UIApplication.shared.open(link)
                            onClose()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.down.circle.fill")
                                Text(notice.version.isEmpty ? "立即更新" : "立即更新 v\(notice.version)")
                            }
                            .font(AnimeFont.s(size: 12.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(AnimeColor.blue, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                    }
                }
            }
            .padding(14)
            .background(.ultraThinMaterial)
            .background(Color.black.opacity(0.52))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
            }
            .shadow(color: .black.opacity(0.45), radius: 22, x: 0, y: 8)
            .padding(.horizontal, 14)
            .padding(.top, 54)
            Spacer()
        }
    }

    // MARK: 样式4 版本更新弹窗

    private var updateCard: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [AnimeColor.blue, Color(red: 0.10, green: 0.55, blue: 0.95)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 82, height: 82)
                Image(systemName: "arrow.down.app.fill")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(.white)
            }
            .shadow(color: AnimeColor.blue.opacity(0.55), radius: 20, x: 0, y: 8)

            Text(notice.version.isEmpty ? "发现新版本" : "发现新版本 v\(notice.version)")
                .font(AnimeFont.s(size: 21, weight: .heavy))
                .foregroundStyle(Color.primary)
                .multilineTextAlignment(.center)

            Text(notice.title.isEmpty ? "软件更新通知" : notice.title)
                .font(AnimeFont.s(size: 14, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.72))
                .multilineTextAlignment(.center)
            badgeRow
            if !notice.content.isEmpty {
                ScrollView(showsIndicators: false) {
                    Text(notice.content)
                        .font(AnimeFont.s(size: 13.5))
                        .foregroundStyle(Color.primary.opacity(0.82))
                        .lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 220)
                .padding(12)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if !notice.url.isEmpty, let link = URL(string: notice.url) {
                Button {
                    UIApplication.shared.open(link)
                    onClose()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text("立即更新")
                    }
                    .font(AnimeFont.s(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(LinearGradient(colors: [AnimeColor.blue, Color(red: 0.10, green: 0.55, blue: 0.95)],
                                               startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            Button("稍后再说") { onClose() }
                .font(AnimeFont.s(size: 13, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.5))
                .buttonStyle(.plain)
                .padding(.top, 2)
        }
        .padding(22)
        .frame(width: min(UIScreen.main.bounds.width - 48, 350))
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(AnimeColor.blue.opacity(0.18), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.5), radius: 28, x: 0, y: 12)
    }

    // MARK: 公共组件

    @ViewBuilder
    private var badgeRow: some View {
        let hasBadge = notice.official || !notice.version.isEmpty || notice.force
        if hasBadge {
            HStack(spacing: 6) {
                if notice.official {
                    Text("官方通知")
                        .font(AnimeFont.s(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color(red: 1.0, green: 0.34, blue: 0.18), in: Capsule())
                }
                if !notice.version.isEmpty {
                    Text("v\(notice.version)")
                        .font(AnimeFont.s(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(AnimeColor.blue, in: Capsule())
                }
                if notice.force {
                    Text("强制更新")
                        .font(AnimeFont.s(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.red.opacity(0.82), in: Capsule())
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func actionButtons(primaryColor: Color) -> some View {
        if !notice.url.isEmpty, let link = URL(string: notice.url) {
            HStack(spacing: 10) {
                Button("关闭") { onClose() }
                    .font(AnimeFont.s(size: 14, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.6))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .buttonStyle(.plain)
                Button {
                    UIApplication.shared.open(link)
                    onClose()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text(notice.version.isEmpty ? "立即更新" : "立即更新 v\(notice.version)")
                    }
                    .font(AnimeFont.s(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(primaryColor, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        } else {
            Button("我知道了") { onClose() }
                .font(AnimeFont.s(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(primaryColor, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .buttonStyle(.plain)
        }
    }
}
