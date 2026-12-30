import SwiftUI

// MARK: - 播放器偏好设置（我的 → 播放器设置）

enum PlayerPrefs {
    static let showResolutionKey = "anime.player.showResolution"
    static let showVideoInfoKey = "anime.player.showVideoInfo"
    static let autoNextKey = "anime.player.autoNext"
    static let resumeProgressKey = "anime.player.resumeProgress"
    static let defaultLandscapeKey = "anime.player.defaultLandscape"

    private static func boolValue(_ key: String, defaultValue: Bool) -> Bool {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: key) == nil { return defaultValue }
        return defaults.bool(forKey: key)
    }

    /// 播放器顶部显示视频分辨率角标
    static var showResolution: Bool { boolValue(showResolutionKey, defaultValue: true) }
    /// 视频播放器左上角悬浮显示视频技术详情
    static var showVideoInfo: Bool { boolValue(showVideoInfoKey, defaultValue: false) }
    /// 播放结束自动播放下一集
    static var autoNext: Bool { boolValue(autoNextKey, defaultValue: true) }
    /// 自动续播上次播放进度
    static var resumeProgress: Bool { boolValue(resumeProgressKey, defaultValue: true) }
    /// 进入播放器默认横屏（关闭则默认竖屏）
    static var defaultLandscape: Bool { boolValue(defaultLandscapeKey, defaultValue: true) }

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

// MARK: - 我的 → 播放器设置

struct AnimePlayerSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PlayerPrefs.showResolutionKey) private var showResolution = true
    @AppStorage(PlayerPrefs.showVideoInfoKey) private var showVideoInfo = false
    @AppStorage(PlayerPrefs.autoNextKey) private var autoNext = true
    @AppStorage(PlayerPrefs.resumeProgressKey) private var resumeProgress = true
    @AppStorage(PlayerPrefs.defaultLandscapeKey) private var defaultLandscape = true

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(L("播放器界面"), systemImage: "play.rectangle.fill")
                                .font(AnimeFont.s(size: 14, weight: .bold))
                                .foregroundStyle(Color.primary)
                            Text(L("以下设置会即时应用到视频播放器与音乐播放器"))
                                .font(AnimeFont.s(size: 11.5))
                                .foregroundStyle(Color.primary.opacity(0.45))
                        }
                        .padding(.top, 4)

                        VStack(spacing: 0) {
                            settingRow(icon: "rectangle.badge.4k", title: L("显示视频分辨率"),
                                       subtitle: L("进度条右上方显示 4K / 1080P / 720P 等分辨率角标"),
                                       isOn: $showResolution)
                            Divider().padding(.leading, 48)
                            settingRow(icon: "info.circle.fill", title: L("视频详情显示"),
                                       subtitle: L("视频播放器左上角悬浮显示分辨率、大小、格式、编码、帧率等详细信息"),
                                       isOn: $showVideoInfo)
                            Divider().padding(.leading, 48)
                            settingRow(icon: "forward.end.alt.fill", title: L("自动播放下一集"),
                                       subtitle: L("当前影片播放结束后自动连播下一集"),
                                       isOn: $autoNext)
                            Divider().padding(.leading, 48)
                            settingRow(icon: "clock.arrow.circlepath", title: L("记忆播放进度"),
                                       subtitle: L("再次播放同一影片时自动续播上次的位置"),
                                       isOn: $resumeProgress)
                            Divider().padding(.leading, 48)
                            settingRow(icon: "arrow.up.left.and.arrow.down.right", title: L("默认横屏播放"),
                                       subtitle: L("开启后进入播放器默认横屏，关闭后默认竖屏"),
                                       isOn: $defaultLandscape)
                        }
                        .background(Color(uiColor: .secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                        }

                        Text(L("提示：分辨率角标会按当前线路名称与播放地址自动识别，并显示在进度条右上方；视频详情显示开启后会在播放器左上角悬浮显示实时技术参数。"))
                            .font(AnimeFont.s(size: 11.5))
                            .foregroundStyle(Color.primary.opacity(0.42))
                            .lineSpacing(3)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle(L("播放器设置"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("完成")) { dismiss() }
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
