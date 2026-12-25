import SwiftUI
import UIKit

/// 远程公告启动弹窗，支持 classic / glass / banner / update 四种样式
struct RemoteNoticePopupView: View {
    let notice: RemoteNotice
    let onClose: () -> Void
    let onOpenSupport: () -> Void

    @State private var appeared = false
    @State private var iconImage: UIImage?

    private var styleKey: String {
        let s = notice.style.lowercased()
        return ["classic", "glass", "banner", "update"].contains(s) ? s : "classic"
    }

    private var iconRaw: String {
        notice.icon.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasImageIcon: Bool {
        let low = iconRaw.lowercased()
        return low.hasPrefix("http://") || low.hasPrefix("https://") || low.hasPrefix("//") || low.hasPrefix("data:image/")
    }

    private var fallbackSymbol: String {
        if notice.url.isEmpty && notice.version.isEmpty {
            return styleKey == "update" ? "arrow.down.app.fill" : (styleKey == "banner" ? "bell.fill" : "megaphone.fill")
        }
        return styleKey == "update" || styleKey == "banner" ? "arrow.down.app.fill" : "arrow.down.circle.fill"
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture {
                    // 不可取消模式下，点击空白处弹窗不消失
                    if notice.cancelable { onClose() }
                }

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
        .task(id: notice.icon) {
            guard hasImageIcon else { iconImage = nil; return }
            let url = iconRaw.hasPrefix("//") ? "https:" + iconRaw : iconRaw
            iconImage = await AnimeImageLoader.shared.load(url, maxPixel: 360)
        }
        .onAppear {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) { appeared = true }
        }
    }

    // MARK: 图标

    @ViewBuilder
    private func iconContent(size: CGFloat, fallbackColor: Color = .white) -> some View {
        if let iconImage {
            Image(uiImage: iconImage)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        } else if !iconRaw.isEmpty && !hasImageIcon && UIImage(systemName: iconRaw) != nil {
            Image(systemName: iconRaw)
                .font(.system(size: size * 0.62, weight: .bold))
                .foregroundStyle(fallbackColor)
                .frame(width: size, height: size)
        } else {
            Image(systemName: fallbackSymbol)
                .font(.system(size: size * 0.62, weight: .bold))
                .foregroundStyle(fallbackColor)
                .frame(width: size, height: size)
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
                    iconContent(size: 54)
                    Text(notice.title.isEmpty ? "公告通知" : notice.title)
                        .font(AnimeFont.s(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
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
            if notice.cancelable {
                HStack {
                    Spacer()
                    closeCircleButton
                }
            }
            iconContent(size: 68)
                .padding(4)
                .background(
                    LinearGradient(colors: [AnimeColor.blue.opacity(0.9), Color.cyan.opacity(0.7)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: Circle()
                )
                .clipShape(Circle())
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

    // MARK: 样式3 顶部横幅弹窗（点击横幅进入在线客服）

    private var bannerCard: some View {
        VStack {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    iconContent(size: 42)
                        .frame(width: 42, height: 42)
                        .background(
                            LinearGradient(colors: [Color(red: 1.0, green: 0.48, blue: 0.20), AnimeColor.blue],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Button {
                        onClose()
                        onOpenSupport()
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(notice.title.isEmpty ? "公告通知" : notice.title)
                                .font(AnimeFont.s(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            badgeRow
                            if !notice.content.isEmpty {
                                Text(notice.content)
                                    .font(AnimeFont.s(size: 13))
                                    .foregroundStyle(.white.opacity(0.8))
                                    .lineSpacing(3)
                                    .lineLimit(3)
                                    .multilineTextAlignment(.leading)
                            }
                            HStack(spacing: 4) {
                                Image(systemName: "bubble.left.and.bubble.right.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("点击横幅进入在线客服")
                                    .font(AnimeFont.s(size: 11, weight: .semibold))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .foregroundStyle(AnimeColor.blue)
                            .padding(.top, 1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if notice.cancelable {
                        Button { onClose() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 26, height: 26)
                                .background(Color.white.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    if notice.showCancel {
                        Button(notice.cancelText) {
                            performNoticeAction(notice.cancelAction, value: notice.cancelValue)
                        }
                        .font(AnimeFont.s(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.82))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.12), in: Capsule())
                        .buttonStyle(.plain)
                    }
                    Button(notice.confirmText) {
                        performNoticeAction(notice.confirmAction, value: notice.confirmValue)
                    }
                    .font(AnimeFont.s(size: 12.5, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(AnimeColor.blue, in: Capsule())
                    .buttonStyle(.plain)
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
                iconContent(size: 58)
            }
            .clipShape(Circle())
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
            actionButtons(primaryColor: Color(red: 0.12, green: 0.56, blue: 0.95))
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

    private var closeCircleButton: some View {
        Button { onClose() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
    }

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
        HStack(spacing: 10) {
            if notice.showCancel {
                Button(notice.cancelText) {
                    performNoticeAction(notice.cancelAction, value: notice.cancelValue)
                }
                .font(AnimeFont.s(size: 14, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.66))
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .buttonStyle(.plain)
            }
            Button(notice.confirmText) {
                performNoticeAction(notice.confirmAction, value: notice.confirmValue)
            }
            .font(AnimeFont.s(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(primaryColor, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .buttonStyle(.plain)
        }
    }

    // MARK: 按钮事件

    private func performNoticeAction(_ action: String, value: String) {
        let mode = action.lowercased()
        switch mode {
        case "url":
            openWebURL(value)
            onClose()
        case "qq":
            openQQGroup(value)
            onClose()
        case "wechat":
            openWeChat()
            onClose()
        case "support":
            onClose()
            onOpenSupport()
        case "exit":
            exitApp()
        default:
            // 什么都不执行：仅关闭弹窗
            onClose()
        }
    }

    private func openWebURL(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let normalized = text.contains("://") ? text : "https://" + text
        if let url = URL(string: normalized), UIApplication.shared.canOpenURL(url) || url.scheme == "https" || url.scheme == "http" {
            UIApplication.shared.open(url)
        }
    }

    private func openQQGroup(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let lower = text.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("mqq") || lower.hasPrefix("qq:") {
            if let url = URL(string: text) { UIApplication.shared.open(url) }
            return
        }
        if Int(text) != nil, let url = URL(string: "mqqapi://card/show_pslcard?src_type=internal&version=1&uin=\(text)&card_type=group&source=qrcode") {
            UIApplication.shared.open(url) { ok in
                if !ok, let web = URL(string: "https://qm.qq.com/cgi-bin/qm/qr?k=\(text)") {
                    DispatchQueue.main.async { UIApplication.shared.open(web) }
                }
            }
            return
        }
        if let web = URL(string: "https://qm.qq.com/cgi-bin/qm/qr?k=\(text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? text)") {
            UIApplication.shared.open(web)
        }
    }

    private func openWeChat() {
        guard let url = URL(string: "weixin://") else { return }
        UIApplication.shared.open(url) { ok in
            if !ok, let web = URL(string: "https://weixin.qq.com/") {
                DispatchQueue.main.async { UIApplication.shared.open(web) }
            }
        }
    }

    private func exitApp() {
        UIApplication.shared.perform(#selector(NSXPCConnection.suspend))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            exit(0)
        }
    }
}
