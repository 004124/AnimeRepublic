import SwiftUI

// MARK: - 播放器偏好设置（我的 → 播放器设置）

enum PlayerPrefs {
    static let showResolutionKey = "anime.player.showResolution"
    static let autoNextKey = "anime.player.autoNext"
    static let loadingAnimationKey = "anime.player.loadingAnimation"
    static let resumeProgressKey = "anime.player.resumeProgress"

    private static func boolValue(_ key: String, defaultValue: Bool) -> Bool {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: key) == nil { return defaultValue }
        return defaults.bool(forKey: key)
    }

    /// 播放器顶部显示视频分辨率角标
    static var showResolution: Bool { boolValue(showResolutionKey, defaultValue: true) }
    /// 播放结束自动播放下一集
    static var autoNext: Bool { boolValue(autoNextKey, defaultValue: true) }
    /// 加载等待使用动画效果
    static var loadingAnimation: Bool { boolValue(loadingAnimationKey, defaultValue: true) }
    /// 自动续播上次播放进度
    static var resumeProgress: Bool { boolValue(resumeProgressKey, defaultValue: true) }

    static func resolutionLabel(source: AnimeSource, url: String) -> String {
        let detected = detectResolution([source.quality, source.name, source.play, url].joined(separator: " "))
        if !detected.isEmpty { return detected }
        return source.quality.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func resolutionLabel(url: String) -> String {
        detectResolution(url)
    }

    private static func detectResolution(_ raw: String) -> String {
        let text = raw.lowercased()
        if text.contains("2160") || text.contains("4k") || text.contains("uhd") { return "4K" }
        if text.contains("1080") || text.contains("fhd") { return "1080P" }
        if text.contains("720") || text.contains("hd") { return "720P" }
        if text.contains("480") { return "480P" }
        if text.contains("360") { return "360P" }
        return ""
    }
}

// MARK: - 播放器加载等待动画

struct AnimeBufferingView: View {
    var title: String = "正在解析播放地址…"
    var compact: Bool = false
    var boxed: Bool = true
    @State private var spin = false
    @State private var pulse = false

    private var ringSize: CGFloat { compact ? 34 : 54 }

    var body: some View {
        VStack(spacing: compact ? 6 : 12) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.16), lineWidth: compact ? 3 : 4)
                Circle()
                    .trim(from: 0, to: 0.72)
                    .stroke(
                        LinearGradient(colors: [AnimeColor.blue, Color.white],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: compact ? 3 : 4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(spin ? 360 : 0))
                Image(systemName: "play.fill")
                    .font(.system(size: compact ? 11 : 16, weight: .bold))
                    .foregroundStyle(.white)
                    .scaleEffect(pulse ? 1.12 : 0.86)
                    .opacity(pulse ? 1 : 0.65)
            }
            .frame(width: ringSize, height: ringSize)

            if !compact {
                Text(title)
                    .font(AnimeFont.s(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.86))
            }
        }
        .padding(.horizontal, compact ? 8 : 22)
        .padding(.vertical, compact ? 8 : 16)
        .background {
            if boxed {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.black.opacity(0.48))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
                    }
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 1.0).repeatForever(autoreverses: false)) {
                spin = true
            }
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

// MARK: - 我的 → 播放器设置

struct AnimePlayerSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PlayerPrefs.showResolutionKey) private var showResolution = true
    @AppStorage(PlayerPrefs.autoNextKey) private var autoNext = true
    @AppStorage(PlayerPrefs.loadingAnimationKey) private var loadingAnimation = true
    @AppStorage(PlayerPrefs.resumeProgressKey) private var resumeProgress = true

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("播放器界面", systemImage: "play.rectangle.fill")
                                .font(AnimeFont.s(size: 14, weight: .bold))
                                .foregroundStyle(Color.primary)
                            Text("以下设置会即时应用到视频播放器与音乐播放器")
                                .font(AnimeFont.s(size: 11.5))
                                .foregroundStyle(Color.primary.opacity(0.45))
                        }
                        .padding(.top, 4)

                        VStack(spacing: 0) {
                            settingRow(icon: "rectangle.badge.4k", title: "显示视频分辨率",
                                       subtitle: "播放器顶部显示 4K / 1080P / 720P 等分辨率角标",
                                       isOn: $showResolution)
                            Divider().padding(.leading, 48)
                            settingRow(icon: "forward.end.alt.fill", title: "自动播放下一集",
                                       subtitle: "当前影片播放结束后自动连播下一集",
                                       isOn: $autoNext)
                            Divider().padding(.leading, 48)
                            settingRow(icon: "wand.and.stars", title: "加载等待动画",
                                       subtitle: "影片解析与缓冲时显示旋转光圈动画效果",
                                       isOn: $loadingAnimation)
                            Divider().padding(.leading, 48)
                            settingRow(icon: "clock.arrow.circlepath", title: "记忆播放进度",
                                       subtitle: "再次播放同一影片时自动续播上次的位置",
                                       isOn: $resumeProgress)
                        }
                        .background(Color(uiColor: .secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                        }

                        AnimeBufferingView(title: "播放器加载动画预览")
                            .frame(maxWidth: .infinity)
                            .padding(.top, 6)
                            .opacity(loadingAnimation ? 1 : 0.35)

                        Text("提示：关闭“加载等待动画”后，播放器仅显示简洁的加载指示；分辨率角标会按当前线路名称与播放地址自动识别。")
                            .font(AnimeFont.s(size: 11.5))
                            .foregroundStyle(Color.primary.opacity(0.42))
                            .lineSpacing(3)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("播放器设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AnimeColor.blue)
                }
            }
        }
    }

    private func settingRow(icon: String, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AnimeColor.blue)
                .frame(width: 28, height: 28)
                .background(AnimeColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AnimeFont.s(size: 14, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.9))
                Text(subtitle)
                    .font(AnimeFont.s(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.45))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(AnimeColor.blue)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}
