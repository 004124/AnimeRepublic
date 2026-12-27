import SwiftUI
import UIKit
import AVFoundation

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
            // 弹窗真正出现时才播放三全音铃声（纯音频播放，不触发震动）
            NoticeSoundPlayer.shared.playTriTone()
            withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) { appeared = true }
        }
        // 维吾尔语/阿拉伯语 RTL 下弹窗也保持中文模式相同的左图右文布局
        .environment(\.layoutDirection, .leftToRight)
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
            Button {
                onClose()
                onOpenSupport()
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    iconContent(size: 42)
                        .frame(width: 42, height: 42)
                        .background(
                            LinearGradient(colors: [Color(red: 1.0, green: 0.48, blue: 0.20), AnimeColor.blue],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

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
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain)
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
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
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

/// 三全音通知铃声播放器：合成三连音 WAV 用 AVAudioPlayer 播放，避免系统震动
final class NoticeSoundPlayer {
    static let shared = NoticeSoundPlayer()
    private var player: AVAudioPlayer?
    private var cachedData: Data?

    func playTriTone() {
        if cachedData == nil { cachedData = Self.loadSystemTriTone() ?? Self.makeTriToneWAV() }
        guard let data = cachedData else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let p = try? AVAudioPlayer(data: data) else { return }
        player = p
        p.prepareToPlay()
        p.play()
    }

    /// 优先读取 iOS 系统三全音（sms-received1.caf = Tri-tone），用 AVAudioPlayer 纯音频播放，
    /// 不调用系统提示音 API，因此不会触发震动；读取不到时回退到内置合成的三全音。
    private static func loadSystemTriTone() -> Data? {
        let candidates = [
            "/System/Library/Audio/UISounds/sms-received1.caf",
            "/System/Library/Audio/UISounds/New/sms-received1.caf",
            "/System/Library/Audio/UISounds/Modern/sms-received1.caf",
            "/System/Library/Audio/UISounds/ReceivedMessage.caf",
            "/System/Library/Audio/UISounds/tritone.caf",
            "/System/Library/Audio/UISounds/New/ReceivedMessage.caf"
        ]
        for path in candidates {
            guard FileManager.default.fileExists(atPath: path) else { continue }
            if let data = try? Data(contentsOf: URL(fileURLWithPath: path)), !data.isEmpty {
                return data
            }
        }
        return nil
    }

    private static func appendU32(_ value: UInt32, to data: inout Data) {
        var v = value.littleEndian
        withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
    }

    private static func appendU16(_ value: UInt16, to data: inout Data) {
        var v = value.littleEndian
        withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
    }

    /// 生成经典三全音（Tri-tone）三连音：E6 → G6 → C7，带短包络
    private static func makeTriToneWAV() -> Data {
        let sampleRate = 44100.0
        let notes: [(freq: Double, duration: Double)] = [
            (1318.51, 0.13), (1567.98, 0.13), (2093.00, 0.26)
        ]
        var samples: [Int16] = []
        for (idx, note) in notes.enumerated() {
            let total = Int(note.duration * sampleRate)
            let attack = max(1, Int(0.008 * sampleRate))
            let release = max(1, Int(0.035 * sampleRate))
            for i in 0..<total {
                let t = Double(i) / sampleRate
                var env = 1.0
                if i < attack { env *= Double(i) / Double(attack) }
                if i > total - release { env *= Double(total - i) / Double(release) }
                let f = note.freq
                let wave = sin(2.0 * Double.pi * f * t) + 0.22 * sin(4.0 * Double.pi * f * t)
                let value = max(-1.0, min(1.0, wave * env * 0.55))
                samples.append(Int16(value * 32767.0))
            }
            if idx < notes.count - 1 {
                samples.append(contentsOf: Array(repeating: 0, count: Int(0.035 * sampleRate)))
            }
        }
        let dataSize = samples.count * 2
        var data = Data()
        data.append(contentsOf: Array("RIFF".utf8))
        appendU32(UInt32(36 + dataSize), to: &data)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        appendU32(16, to: &data)
        appendU16(1, to: &data)                            // PCM
        appendU16(1, to: &data)                            // mono
        appendU32(UInt32(sampleRate), to: &data)
        appendU32(UInt32(sampleRate) * 2, to: &data)
        appendU16(2, to: &data)
        appendU16(16, to: &data)
        data.append(contentsOf: Array("data".utf8))
        appendU32(UInt32(dataSize), to: &data)
        for sample in samples {
            var s = sample.littleEndian
            withUnsafeBytes(of: &s) { data.append(contentsOf: $0) }
        }
        return data
    }
}
