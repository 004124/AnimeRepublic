import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - 字幕 / 音轨模型（来自 libmpv track-list）

struct MPVTrack: Identifiable, Equatable {
    let id: Int
    let type: String          // video / audio / sub
    let title: String
    let lang: String
    let codec: String
    let selected: Bool
    let external: Bool
    let isDefault: Bool
    let albumart: Bool
    let channels: Int
    let sampleRate: Int

    var displayName: String {
        if !title.isEmpty { return title }
        if !lang.isEmpty {
            switch type {
            case "sub": return "\(lang.uppercased()) 字幕 #\(id)"
            case "audio": return "\(lang.uppercased()) 音轨 #\(id)"
            default: return "\(lang.uppercased()) #\(id)"
            }
        }
        switch type {
        case "sub": return "字幕 #\(id)"
        case "audio": return "音轨 #\(id)"
        default: return "#\(id)"
        }
    }

    var detailText: String {
        var parts: [String] = []
        if !lang.isEmpty && !title.isEmpty { parts.append(lang.uppercased()) }
        if !codec.isEmpty {
            let c = codec.lowercased()
            if c.contains("subrip") || c.contains("srt") { parts.append("SRT") }
            else if c.contains("ass") || c.contains("ssa") { parts.append("ASS") }
            else if c.contains("webvtt") || c.contains("vtt") { parts.append("VTT") }
            else if c.contains("pgs") || c.contains("hdmv") { parts.append("PGS") }
            else if c.contains("dvd") { parts.append("DVD") }
            else if c.contains("aac") { parts.append("AAC") }
            else if c.contains("opus") { parts.append("Opus") }
            else if c.contains("flac") { parts.append("FLAC") }
            else if c.contains("ac3") || c.contains("eac3") { parts.append("AC-3") }
            else if c.contains("mp3") { parts.append("MP3") }
            else if c.contains("truehd") { parts.append("TrueHD") }
            else if c.contains("dts") { parts.append("DTS") }
            else { parts.append(codec) }
        }
        if type == "audio" && channels > 0 {
            switch channels {
            case 1: parts.append("单声道")
            case 2: parts.append("立体声")
            case 6: parts.append("5.1")
            case 8: parts.append("7.1")
            default: parts.append("\(channels) 声道")
            }
        }
        if type == "audio" && sampleRate > 0 {
            parts.append("\(sampleRate / 1000) kHz")
        }
        if external { parts.append("外挂") }
        if isDefault { parts.append("默认") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 字幕样式与持久化

struct SubtitleStyle: Codable, Equatable {
    /// mpv sub-font-size（默认 55）
    var fontSize: Double = 55
    /// 文字颜色 #RRGGBB
    var fontColor: String = "#FFFFFF"
    /// 文字不透明度 0...1
    var textOpacity: Double = 1.0
    /// 竖向位置 0（顶部）...100（底部）
    var position: Double = 92
    /// 水平对齐 left / center / right
    var alignX: String = "center"
    /// 是否绘制字幕背景
    var backgroundEnabled: Bool = true
    /// 背景颜色 #RRGGBB
    var backgroundColor: String = "#000000"
    /// 背景不透明度 0...1
    var backgroundOpacity: Double = 0.55
    /// 背景框内边距（mpv sub-shadow-offset，在 background-box 模式下控制背景框边距）
    var backgroundPadding: Double = 3.0
    /// 是否开启文字描边
    var outlineEnabled: Bool = true
    /// 描边粗细（mpv sub-border-size / sub-outline-size）
    var outlineSize: Double = 1.65
    /// 描边颜色 #RRGGBB
    var outlineColor: String = "#000000"
    /// 描边不透明度 0...1
    var outlineOpacity: Double = 0.9
    /// 强制覆盖 ASS/SSA 字幕自带样式
    var forceOverride: Bool = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 55
        fontColor = try c.decodeIfPresent(String.self, forKey: .fontColor) ?? "#FFFFFF"
        textOpacity = try c.decodeIfPresent(Double.self, forKey: .textOpacity) ?? 1.0
        position = try c.decodeIfPresent(Double.self, forKey: .position) ?? 92
        alignX = try c.decodeIfPresent(String.self, forKey: .alignX) ?? "center"
        backgroundEnabled = try c.decodeIfPresent(Bool.self, forKey: .backgroundEnabled) ?? true
        backgroundColor = try c.decodeIfPresent(String.self, forKey: .backgroundColor) ?? "#000000"
        backgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? 0.55
        backgroundPadding = try c.decodeIfPresent(Double.self, forKey: .backgroundPadding) ?? 3.0
        outlineEnabled = try c.decodeIfPresent(Bool.self, forKey: .outlineEnabled) ?? true
        outlineSize = try c.decodeIfPresent(Double.self, forKey: .outlineSize) ?? 1.65
        outlineColor = try c.decodeIfPresent(String.self, forKey: .outlineColor) ?? "#000000"
        outlineOpacity = try c.decodeIfPresent(Double.self, forKey: .outlineOpacity) ?? 0.9
        forceOverride = try c.decodeIfPresent(Bool.self, forKey: .forceOverride) ?? true
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(fontSize, forKey: .fontSize)
        try c.encode(fontColor, forKey: .fontColor)
        try c.encode(textOpacity, forKey: .textOpacity)
        try c.encode(position, forKey: .position)
        try c.encode(alignX, forKey: .alignX)
        try c.encode(backgroundEnabled, forKey: .backgroundEnabled)
        try c.encode(backgroundColor, forKey: .backgroundColor)
        try c.encode(backgroundOpacity, forKey: .backgroundOpacity)
        try c.encode(backgroundPadding, forKey: .backgroundPadding)
        try c.encode(outlineEnabled, forKey: .outlineEnabled)
        try c.encode(outlineSize, forKey: .outlineSize)
        try c.encode(outlineColor, forKey: .outlineColor)
        try c.encode(outlineOpacity, forKey: .outlineOpacity)
        try c.encode(forceOverride, forKey: .forceOverride)
    }

    func clamped() -> SubtitleStyle {
        var s = self
        s.fontSize = min(max(s.fontSize, 20), 100)
        s.textOpacity = min(max(s.textOpacity, 0.05), 1)
        s.position = min(max(s.position, 0), 100)
        s.backgroundOpacity = min(max(s.backgroundOpacity, 0.0), 1)
        s.backgroundPadding = min(max(s.backgroundPadding, 0.0), 10)
        s.outlineSize = min(max(s.outlineSize, 0.0), 10)
        s.outlineOpacity = min(max(s.outlineOpacity, 0.0), 1)
        if !["left", "center", "right"].contains(s.alignX) { s.alignX = "center" }
        return s
    }
}

enum SubtitlePrefs {
    static let styleKey = "anime.player.subtitleStyle"
    static let enabledKey = "anime.player.subtitlesEnabled"

    static var enabled: Bool {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: enabledKey) == nil { return true }
        return defaults.bool(forKey: enabledKey)
    }

    static var current: SubtitleStyle {
        guard let data = UserDefaults.standard.data(forKey: styleKey),
              let decoded = try? JSONDecoder().decode(SubtitleStyle.self, from: data) else {
            return SubtitleStyle()
        }
        return decoded.clamped()
    }

    static func save(_ style: SubtitleStyle) {
        if let data = try? JSONEncoder().encode(style.clamped()) {
            UserDefaults.standard.set(data, forKey: styleKey)
        }
    }

    static func setEnabled(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: enabledKey)
    }
}

// MARK: - 颜色工具

extension Color {
    init(hexString: String) {
        self.init(uiColor: UIColor(hexString: hexString))
    }
}

extension UIColor {
    convenience init(hexString: String) {
        var text = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: text).scanHexInt64(&value)
        if text.count == 6 {
            let r = CGFloat((value >> 16) & 0xFF) / 255.0
            let g = CGFloat((value >> 8) & 0xFF) / 255.0
            let b = CGFloat(value & 0xFF) / 255.0
            self.init(red: r, green: g, blue: b, alpha: 1)
        } else {
            self.init(white: 1, alpha: 1)
        }
    }

    var hexRGBString: String {
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        if getRed(&r, green: &g, blue: &b, alpha: &a) {
            return String(format: "#%02X%02X%02X",
                          Int(round(min(max(r, 0), 1) * 255)),
                          Int(round(min(max(g, 0), 1) * 255)),
                          Int(round(min(max(b, 0), 1) * 255)))
        }
        return "#FFFFFF"
    }
}

// MARK: - 字幕 / 音轨 / 样式面板

struct PlayerTracksPanel: View {
    @ObservedObject var vm: AnimePlayerViewModel
    var onClose: () -> Void

    private enum Tab: String, CaseIterable {
        case subtitles = "字幕"
        case audio = "音轨"
        case style = "样式"

        var icon: String {
            switch self {
            case .subtitles: return "captions.bubble"
            case .audio: return "waveform"
            case .style: return "textformat.size"
            }
        }
    }

    @State private var tab: Tab = .subtitles
    @State private var style: SubtitleStyle = SubtitlePrefs.current
    @State private var showImporter = false
    @State private var importError: String?

    private var subtitleTracks: [MPVTrack] {
        vm.tracks.filter { $0.type == "sub" && !$0.albumart }
    }

    private var audioTracks: [MPVTrack] {
        vm.tracks.filter { $0.type == "audio" && !$0.albumart }
    }

    private var hasSelectedSubtitle: Bool {
        subtitleTracks.contains { $0.selected }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            tabBar
            Divider().overlay(Color.white.opacity(0.12))
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    switch tab {
                    case .subtitles: subtitleTab
                    case .audio: audioTab
                    case .style: styleTab
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: Self.subtitleTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { vm.addExternalSubtitle(url) }
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
    }

    private static var subtitleTypes: [UTType] {
        var types: [UTType] = [.plainText]
        for ext in ["srt", "ass", "ssa", "vtt", "sub"] {
            if let t = UTType(filenameExtension: ext), !types.contains(t) {
                types.insert(t, at: 0)
            }
        }
        return types
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("字幕与音轨"))
                    .font(AnimeFont.fixed(size: 17))
                    .foregroundStyle(.white)
                Text(L("选择字幕 / 音轨，调整字幕样式"))
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                Image(systemName: "captions.bubble.fill")
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(vm.subtitlesEnabled ? AnimeColor.blue : Color.white.opacity(0.35))
                Toggle("", isOn: Binding(get: { vm.subtitlesEnabled }, set: { vm.setSubtitlesEnabled($0) }))
                    .labelsHidden()
                    .tint(AnimeColor.blue)
                    .scaleEffect(0.82)
            }
            Button(L("关闭")) { onClose() }
                .font(AnimeFont.fixed(size: 13.5))
                .foregroundStyle(AnimeColor.blue)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(Tab.allCases, id: \.self) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { tab = item }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: item.icon)
                            .font(AnimeFont.fixed(size: 11.5))
                        Text(L(item.rawValue))
                            .font(AnimeFont.fixed(size: 12.5))
                    }
                    .foregroundStyle(tab == item ? .white : Color.white.opacity(0.62))
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .background(tab == item ? AnimeColor.blue.opacity(0.85) : Color.white.opacity(0.08),
                                in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: 字幕

    @ViewBuilder
    private var subtitleTab: some View {
        HStack(spacing: 8) {
            Button {
                showImporter = true
            } label: {
                Label(L("加载本地字幕文件"), systemImage: "plus.circle.fill")
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .padding(.top, 4)

        if let importError {
            Text(importError)
                .font(AnimeFont.fixed(size: 11))
                .foregroundStyle(AnimeColor.orange)
                .fixedSize(horizontal: false, vertical: true)
        }

        if subtitleTracks.isEmpty {
            emptyHint(L("当前视频没有内嵌字幕，可点上方按钮加载本地 .srt / .ass 字幕文件"))
        } else {
            trackRow(title: L("关闭字幕"), detail: L("不显示任何字幕轨道"),
                     selected: !hasSelectedSubtitle, icon: "xmark.circle") {
                vm.selectSubtitle(id: nil)
            }
            ForEach(subtitleTracks) { track in
                trackRow(title: track.displayName,
                         detail: track.detailText,
                         selected: track.selected && hasSelectedSubtitle,
                         icon: "captions.bubble") {
                    vm.selectSubtitle(id: track.id)
                }
            }
        }
    }

    // MARK: 音轨

    @ViewBuilder
    private var audioTab: some View {
        if audioTracks.isEmpty {
            emptyHint(L("当前视频没有可切换的音轨"))
        } else {
            ForEach(audioTracks) { track in
                trackRow(title: track.displayName,
                         detail: track.detailText,
                         selected: track.selected,
                         icon: "waveform") {
                    vm.selectAudio(id: track.id)
                }
            }
            if audioTracks.count > 1 {
                Text(L("提示：部分 m3u8 片源会同时包含多条音轨（如国语 / 日语 / B站音轨），切换后立即生效。"))
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineSpacing(2)
                    .padding(.top, 4)
            }
        }
    }

    private func trackRow(title: String, detail: String, selected: Bool, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(selected ? AnimeColor.blue : Color.white.opacity(0.55))
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AnimeFont.fixed(size: 13.5))
                        .foregroundStyle(selected ? AnimeColor.blue : Color.white.opacity(0.92))
                        .lineLimit(1)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(AnimeFont.fixed(size: 10.5))
                            .foregroundStyle(.white.opacity(0.48))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(AnimeColor.blue)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(selected ? AnimeColor.blue.opacity(0.16) : Color.white.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text)
            .font(AnimeFont.fixed(size: 12))
            .foregroundStyle(.white.opacity(0.55))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .padding(.top, 4)
    }

    // MARK: 样式

    @ViewBuilder
    private var styleTab: some View {
        // 预览
        VStack(alignment: .leading, spacing: 6) {
            Text(L("预览"))
                .font(AnimeFont.fixed(size: 11))
                .foregroundStyle(.white.opacity(0.5))
            Text(L("字幕预览效果"))
                .font(.system(size: max(12, CGFloat(style.fontSize) * 0.42), weight: .semibold))
                .foregroundStyle(Color(hexString: style.fontColor).opacity(style.textOpacity))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    style.backgroundEnabled
                        ? Color(hexString: style.backgroundColor).opacity(style.backgroundOpacity)
                        : Color.clear,
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
                .frame(maxWidth: .infinity, alignment: previewAlignment)
        }
        .padding(12)
        .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))

        styleToggleRow(icon: "textformat", title: L("强制覆盖字幕样式"),
                       subtitle: L("开启后 ASS/SSA 特效字幕也会应用下方字号、颜色等设置"),
                       isOn: styleBinding(\.forceOverride))

        styleSliderRow(title: L("字号"), valueText: "\(Int(style.fontSize))",
                       range: 20...100, step: 1, value: styleBinding(\.fontSize))

        styleSliderRow(title: L("文字不透明度"), valueText: "\(Int(round(style.textOpacity * 100)))%",
                       range: 0.05...1, step: 0.05, value: styleBinding(\.textOpacity))

        HStack(spacing: 10) {
            Text(L("文字颜色"))
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(.white.opacity(0.9))
            Spacer()
            ColorPicker("", selection: colorBinding(\.fontColor), supportsOpacity: false)
                .labelsHidden()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

        styleSliderRow(title: L("垂直位置"), valueText: positionText(style.position),
                       range: 0...100, step: 1, value: styleBinding(\.position))

        HStack(spacing: 8) {
            Text(L("水平对齐"))
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(.white.opacity(0.9))
            Spacer(minLength: 4)
            ForEach(["left", "center", "right"], id: \.self) { value in
                Button {
                    updateStyle { $0.alignX = value }
                } label: {
                    Text(L(value == "left" ? "左" : (value == "right" ? "右" : "中")))
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(style.alignX == value ? .white : Color.white.opacity(0.7))
                        .frame(width: 44, height: 30)
                        .background(style.alignX == value ? AnimeColor.blue : Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

        styleToggleRow(icon: "rectangle.fill", title: L("字幕背景"),
                       subtitle: L("在字幕文字后方显示半透明背景条"),
                       isOn: styleBinding(\.backgroundEnabled))

        if style.backgroundEnabled {
            HStack(spacing: 10) {
                Text(L("背景颜色"))
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                ColorPicker("", selection: colorBinding(\.backgroundColor), supportsOpacity: false)
                    .labelsHidden()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            styleSliderRow(title: L("背景不透明度"), valueText: "\(Int(round(style.backgroundOpacity * 100)))%",
                           range: 0...1, step: 0.05, value: styleBinding(\.backgroundOpacity))

            styleSliderRow(title: L("背景边距"), valueText: String(format: "%.1f", style.backgroundPadding),
                           range: 0...8, step: 0.5, value: styleBinding(\.backgroundPadding))
        }

        styleToggleRow(icon: "character", title: L("文字描边"),
                       subtitle: L("关闭后字幕文字不带描边，只保留文字与可选背景框"),
                       isOn: styleBinding(\.outlineEnabled))

        if style.outlineEnabled {
            styleSliderRow(title: L("描边粗细"), valueText: String(format: "%.2f", style.outlineSize),
                           range: 0...6, step: 0.25, value: styleBinding(\.outlineSize))

            HStack(spacing: 10) {
                Text(L("描边颜色"))
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                ColorPicker("", selection: colorBinding(\.outlineColor), supportsOpacity: false)
                    .labelsHidden()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            styleSliderRow(title: L("描边不透明度"), valueText: "\(Int(round(style.outlineOpacity * 100)))%",
                           range: 0...1, step: 0.05, value: styleBinding(\.outlineOpacity))
        }

        Button {
            let defaults = SubtitleStyle()
            style = defaults
            SubtitlePrefs.save(defaults)
            vm.applySubtitleStyle(defaults)
        } label: {
            Label(L("恢复默认样式"), systemImage: "arrow.counterclockwise")
                .font(AnimeFont.fixed(size: 12.5))
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(Color.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private var previewAlignment: Alignment {
        switch style.alignX {
        case "left": return .leading
        case "right": return .trailing
        default: return .center
        }
    }

    private func positionText(_ value: Double) -> String {
        if value <= 15 { return L("顶部") }
        if value <= 45 { return L("偏上") }
        if value < 70 { return L("居中") }
        if value < 88 { return L("偏下") }
        return L("底部")
    }

    private func styleBinding<T>(_ keyPath: WritableKeyPath<SubtitleStyle, T>) -> Binding<T> {
        Binding(
            get: { style[keyPath: keyPath] },
            set: { newValue in
                updateStyle { $0[keyPath: keyPath] = newValue }
            }
        )
    }

    private func colorBinding(_ keyPath: WritableKeyPath<SubtitleStyle, String>) -> Binding<Color> {
        Binding(
            get: { Color(hexString: style[keyPath: keyPath]) },
            set: { newColor in
                let hex = UIColor(newColor).hexRGBString
                updateStyle { $0[keyPath: keyPath] = hex }
            }
        )
    }

    private func updateStyle(_ transform: (inout SubtitleStyle) -> Void) {
        var next = style
        transform(&next)
        next = next.clamped()
        style = next
        SubtitlePrefs.save(next)
        vm.applySubtitleStyle(next)
    }

    private func styleToggleRow(icon: String, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(AnimeColor.blue)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white.opacity(0.92))
                Text(subtitle)
                    .font(AnimeFont.fixed(size: 10.5))
                    .foregroundStyle(.white.opacity(0.48))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(AnimeColor.blue)
                .scaleEffect(0.85)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func styleSliderRow(title: String, valueText: String, range: ClosedRange<Double>, step: Double, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text(valueText)
                    .font(AnimeFont.fixed(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.62))
            }
            Slider(value: value, in: range, step: step)
                .tint(AnimeColor.blue)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
