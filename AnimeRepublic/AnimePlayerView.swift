import SwiftUI
import AVFoundation
import AVKit
import CoreMedia
import UIKit
import MediaPlayer

struct PlayRequest: Identifiable, Hashable {
    let id = UUID()
    let animeId: String
    let animeName: String
    let pic: String
    let source: AnimeSource
    let startIndex: Int
    let resumePosition: Double
    var siteSubID: String = ""
    var siteKey: String = ""
    var siteName: String = ""
    var saveHistory: Bool = true
    var isLive: Bool = false
    var liveChannels: [LiveChannelRef] = []
    var liveIndex: Int = 0
}

struct LiveChannelRef: Hashable {
    let name: String
    let url: String
    let group: String
}

// MARK: - 播放直链解析（播放器与详情页复制共用）

enum AnimeURLResolver {
    static let audioSeparator = "\u{1F}"

    static func splitAudio(_ raw: String) -> (video: String, audio: String?) {
        let parts = raw.components(separatedBy: audioSeparator)
        let video = parts.first ?? raw
        let audio = parts.count > 1 && !parts[1].isEmpty ? parts[1] : nil
        return (video, audio)
    }

    static func cleanURL(_ raw: String) -> String {
        splitAudio(raw).video
    }

    static func resolve(source: AnimeSource, index: Int, vid: String) async throws -> String {
        let episode = source.episodes.indices.contains(index) ? source.episodes[index] : ""
        let play = source.play
        let quality = source.quality
        if !source.drpyExt.isEmpty {
            let epId = source.directURLs.indices.contains(index)
                ? source.directURLs[index]
                : (source.episodes.indices.contains(index) ? source.episodes[index] : episode)
            return try await DrpyEngine.shared.playURL(ext: source.drpyExt, flag: source.play, id: epId)
        }
        if source.directURLs.indices.contains(index) {
            let raw = source.directURLs[index]
            if raw.hasPrefix("sinzar://") {
                let s = String(raw.dropFirst("sinzar://".count))
                let parts = s.split(separator: "/").map(String.init)
                let movieID = parts.first ?? vid
                let setIndex = parts.count > 1 ? (Int(parts[1]) ?? index + 1) : index + 1
                return try await BuiltinSinzar.resolvePlayURL(movieID: movieID, setIndex: setIndex)
            }
            if raw.hasPrefix("koznak://") {
                let rest = String(raw.dropFirst("koznak://".count))
                let parts = rest.split(separator: "/", maxSplits: 1).map(String.init)
                let videoID = parts.first ?? vid
                let epIndex = parts.count > 1 ? (Int(parts[1]) ?? index) : index
                return try await BuiltinKoznak.resolvePlayURL(videoID: videoID, index: epIndex)
            }
            if raw.hasPrefix("kuwo:") {
                return try await BuiltinHanxiaoquan.playURL(songId: String(raw.dropFirst(5)))
            }
            return raw
        }
        return try await AnimeAPI.resolvePlayURL(vid: vid, play: play, episode: episode, quality: quality)
    }
}

// MARK: - 播放器视图模型

final class AnimePlayerViewModel: ObservableObject {
    let mpv = MPVPlayerEngine()
    let request: PlayRequest

    @Published var isPlaying = false
    @Published var isLoading = true
    @Published var errorText: String?
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var controlsVisible = true
    @Published var speed: Double = 1.0
    @Published var currentIndex: Int
    @Published var liveIndex: Int
    @Published var resolvedURL: String = ""
    @Published var isPortraitVideo: Bool?
    @Published var videoInfo: VideoTechnicalInfo?
    @Published var tracks: [MPVTrack] = []
    @Published var subtitlesEnabled: Bool = SubtitlePrefs.enabled

    var onSaveProgress: ((Double, Double, Int, Bool) -> Void)?

    private var hideTimer: Timer?
    private var saveTimer: Timer?
    private var lastInteraction = Date()
    private var loadToken = 0
    private var externalSubtitleScopes: [URL] = []

    init(request: PlayRequest) {
        self.request = request
        self.currentIndex = request.startIndex
        self.liveIndex = request.liveIndex
        prepareAudioSession()
        mpv.onTimeUpdate = { [weak self] time, total in
            guard let self else { return }
            if time.isFinite && time >= 0 { self.currentTime = time }
            if total.isFinite && total > 0 { self.duration = total }
        }
        mpv.onPlayingChanged = { [weak self] playing in
            self?.isPlaying = playing
        }
        mpv.onLoadingChanged = { [weak self] loading in
            self?.isLoading = loading
        }
        mpv.onBuffering = { [weak self] buffering in
            guard let self else { return }
            if buffering {
                self.isLoading = true
            } else if self.errorText == nil {
                self.isLoading = false
            }
        }
        mpv.onError = { [weak self] message in
            guard let self else { return }
            self.isLoading = false
            self.isPlaying = false
            self.errorText = message
        }
        mpv.onEOF = { [weak self] in
            guard let self else { return }
            if !self.isLoading { self.nextEpisode(auto: true) }
        }
        mpv.onVideoAspect = { [weak self] aspect in
            let portrait = aspect < 0.95
            if self?.isPortraitVideo != portrait {
                self?.isPortraitVideo = portrait
            }
        }
        mpv.onVideoInfo = { [weak self] info in
            self?.videoInfo = info
        }
        mpv.onTracksChanged = { [weak self] tracks in
            self?.tracks = tracks
        }
        mpv.onSubtitleVisibilityChanged = { [weak self] visible in
            self?.subtitlesEnabled = visible
        }
        hideTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.hideTick()
        }
        saveTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.save(completed: false)
        }
    }

    deinit {
        save(completed: false)
        hideTimer?.invalidate()
        saveTimer?.invalidate()
        mpv.shutdown()
        for url in externalSubtitleScopes {
            url.stopAccessingSecurityScopedResource()
        }
    }

    /// 离开播放页：保存进度并立即停止播放（防止回到首页/其它页面还有声音）
    func stop() {
        save(completed: false)
        stopPlayback()
    }

    private func stopPlayback() {
        loadToken += 1
        mpv.stopPlayback()
        isPlaying = false
        isLoading = false
        hideTimer?.invalidate()
        saveTimer?.invalidate()
    }

    // MARK: 对外

    func start() {
        load(index: currentIndex, resume: request.resumePosition)
    }

    func retry() {
        load(index: currentIndex, resume: currentTime)
    }

    func togglePlay() {
        // 播放结束后 mpv 已回到 idle：点击播放重新加载当前集
        if mpv.isIdleActive {
            load(index: currentIndex, resume: 0)
            return
        }
        // 以 mpv 的真实 pause 状态为准切换，避免 isPlaying 状态偶发不同步时点击无反应
        let paused = mpv.isPaused ?? !isPlaying
        if paused {
            if duration > 0 && currentTime >= duration - 0.3 {
                seek(to: 0)
            }
            mpv.play()
            isPlaying = true
        } else {
            mpv.pause()
            isPlaying = false
        }
    }

    func seek(to value: Double) {
        let upper = duration > 0 ? duration : max(value, 0)
        let clamped = min(max(value, 0), max(upper, 0))
        mpv.seek(to: clamped)
        currentTime = clamped
    }

    func setSpeed(_ value: Double) {
        speed = value
        mpv.setSpeed(value)
    }

    // MARK: 字幕 / 音轨

    func setSubtitlesEnabled(_ enabled: Bool) {
        subtitlesEnabled = enabled
        SubtitlePrefs.setEnabled(enabled)
        mpv.setSubtitleVisibility(enabled)
    }

    func selectSubtitle(id: Int?) {
        mpv.selectSubtitle(id: id)
        if id != nil && !subtitlesEnabled {
            subtitlesEnabled = true
            SubtitlePrefs.setEnabled(true)
        }
    }

    func selectAudio(id: Int?) {
        mpv.selectAudio(id: id)
    }

    func applySubtitleStyle(_ style: SubtitleStyle) {
        mpv.applySubtitleStyle(style)
    }

    func reapplyAspect() {
        mpv.reapplyAspectMode()
    }

    func addExternalSubtitle(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        if scoped { externalSubtitleScopes.append(url) }
        let title = url.deletingPathExtension().lastPathComponent
        mpv.addExternalSubtitle(path: url.path, title: title, lang: "")
        if !subtitlesEnabled {
            subtitlesEnabled = true
            SubtitlePrefs.setEnabled(true)
        }
    }

    func nextEpisode(auto: Bool = false) {
        guard currentIndex + 1 < request.source.episodes.count else {
            if auto { save(completed: true); isPlaying = false; controlsVisible = true }
            return
        }
        if auto && !PlayerPrefs.autoNext {
            save(completed: false)
            isPlaying = false
            controlsVisible = true
            return
        }
        save(completed: false)
        currentIndex += 1
        load(index: currentIndex, resume: 0)
    }

    func previousEpisode() {
        guard currentIndex > 0 else { return }
        save(completed: false)
        currentIndex -= 1
        load(index: currentIndex, resume: 0)
    }

    func playEpisode(at index: Int) {
        guard request.source.episodes.indices.contains(index), index != currentIndex else { return }
        save(completed: false)
        currentIndex = index
        load(index: currentIndex, resume: 0)
    }

    func bumpInteraction() {
        lastInteraction = Date()
        if !controlsVisible {
            withAnimation(.easeInOut(duration: 0.18)) { controlsVisible = true }
        }
    }

    func toggleControls() {
        withAnimation(.easeInOut(duration: 0.18)) {
            controlsVisible.toggle()
            lastInteraction = Date()
        }
    }

    func save(completed: Bool = false) {
        onSaveProgress?(currentTime, duration, currentIndex, completed)
    }

    var episodeTitle: String {
        if request.isLive {
            let list = request.liveChannels
            return list.indices.contains(liveIndex) ? list[liveIndex].name : request.animeName
        }
        let eps = request.source.episodes
        return eps.indices.contains(currentIndex) ? eps[currentIndex] : "第 \(currentIndex + 1) 集"
    }

    /// 直播切换到指定频道
    func switchLive(to index: Int) {
        guard request.isLive, request.liveChannels.indices.contains(index), index != liveIndex else { return }
        liveIndex = index
        load(index: currentIndex, resume: 0)
    }

    var hasNext: Bool { currentIndex + 1 < request.source.episodes.count }
    var hasPrevious: Bool { currentIndex > 0 }

    // MARK: 内部

    private func prepareAudioSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    /// 解析当前集的实际播放地址（drpy / 内置源 / kuwo / 直链 / 默认 API）
    private func resolveURLString(index: Int) async throws -> String {
        if request.isLive, request.liveChannels.indices.contains(liveIndex) {
            return request.liveChannels[liveIndex].url
        }
        return try await AnimeURLResolver.resolve(source: request.source, index: index, vid: request.animeId)
    }

    private func load(index: Int, resume: Double) {
        guard request.source.episodes.indices.contains(index) else { return }
        loadToken += 1
        let token = loadToken
        isPlaying = false
        isLoading = true
        errorText = nil
        currentTime = 0
        duration = 0
        isPortraitVideo = nil
        videoInfo = nil
        tracks = []
        mpv.stopPlayback()

        Task {
            do {
                let resolved = try await resolveURLString(index: index)
                let split = AnimeURLResolver.splitAudio(resolved)
                let urlString = split.video
                guard let url = URL(string: urlString) else {
                    throw AnimeError.message("播放地址无效")
                }
                let headers = AnimePlayerViewModel.httpHeaders(for: url)
                await MainActor.run {
                    guard token == self.loadToken else { return }
                    self.resolvedURL = urlString
                    self.mpv.load(url: urlString, headers: headers, startTime: resume, speed: self.speed, audioURL: split.audio)
                }
            } catch {
                await MainActor.run {
                    guard token == self.loadToken else { return }
                    self.isLoading = false
                    self.errorText = error.localizedDescription
                }
            }
        }
    }

    /// MPV 播放请求头
    static func httpHeaders(for url: URL) -> [String: String] {
        let host = url.host?.lowercased() ?? ""
        var headers: [String: String] = ["User-Agent": AnimeAPI.ua]
        // 小红书 CDN（xhscdn）带其它 Referer 会返回 403
        if host.contains("xhscdn") || host.contains("xiaohongshu") {
            headers["Referer"] = "https://www.xiaohongshu.com/"
        }
        if host.contains("kuwo") {
            headers["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
            headers["Referer"] = "https://www.kuwo.cn/"
        }
        // B 站 CDN（bilivideo / mountaintoys / hdslb 等）必须带 bilibili Referer，否则 403
        if host.contains("bilivideo") || host.contains("mountaintoys") || host.contains("hdslb") || host.contains("bilibili") {
            headers["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/117.0.0.0 Safari/537.36"
            headers["Referer"] = "https://www.bilibili.com/"
            headers["Origin"] = "https://www.bilibili.com"
        }
        return headers
    }

    static func assetOptions(for url: URL) -> [String: Any] {
        let host = url.host?.lowercased() ?? ""
        let headerFields = httpHeaders(for: url)
        var options: [String: Any] = ["AVURLAssetHTTPHeaderFieldsKey": headerFields]
        let ext = url.pathExtension.lowercased()
        if ["png", "jpg", "jpeg", "webp", "gif", "bmp"].contains(ext) || host.contains("xhscdn") {
            options["AVURLAssetOutOfBandMIMETypeKey"] = "video/mp4"
        }
        return options
    }

    private func hideTick() {
        guard isPlaying, controlsVisible else { return }
        if Date().timeIntervalSince(lastInteraction) > 3.5 {
            withAnimation(.easeInOut(duration: 0.2)) { controlsVisible = false }
        }
    }
}

// MARK: - 播放页面

struct AnimePlayerView: View {
    let request: PlayRequest
    var onClose: (() -> Void)?

    private static let playerClockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    @EnvironmentObject private var library: AnimeLibrary
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm: AnimePlayerViewModel

    @State private var scrubbing = false
    @State private var scrubValue: Double = 0
    @State private var landscape = false
    @State private var orientationLockedByUser = false
    @State private var locked = false
    @State private var showUnlockHint = false
    @State private var showEpisodes = false
    @State private var showTracksPanel = false
    @State private var aspectMode = 0
    @State private var showVideoInfo = false

    // 手势：左半屏上下=亮度，右半屏上下=音量，左右=进度
    private enum DragKind { case none, seek, brightness, volume }
    @State private var dragKind: DragKind = .none
    @State private var dragStartTime: Double = 0
    @State private var dragPreviewTime: Double = 0
    @State private var dragStartValue: Double = 0
    @State private var hudKind: DragKind = .none
    @State private var hudValue: Double = 0
    @State private var hudSeekTime: Double = 0
    @State private var hudVisible = false
    @State private var dragIgnored = false
    @State private var showLiveChannels = false
    @State private var centerToast: String?

    init(request: PlayRequest, onClose: (() -> Void)? = nil) {
        self.request = request
        self.onClose = onClose
        _vm = StateObject(wrappedValue: AnimePlayerViewModel(request: request))
    }

    private func closePlayer() {
        vm.stop()
        if let onClose {
            onClose()
        } else {
            dismiss()
        }
    }

    private func applyOrientation(landscape value: Bool) {
        landscape = value
        AnimeOrientation.force(value ? .landscapeRight : .portrait)
    }

    private func toggleOrientation() {
        orientationLockedByUser = true
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let currentlyLandscape = scene?.interfaceOrientation.isLandscape ?? landscape
        let target = !currentlyLandscape
        applyOrientation(landscape: target)
        if let scene {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                if scene.interfaceOrientation.isLandscape != target {
                    AnimeOrientation.force(target ? .landscapeRight : .portrait)
                }
            }
        }
        vm.bumpInteraction()
    }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                playerBody(size: geo.size)
            }
            if showEpisodes {
                GeometryReader { geo in
                    ZStack(alignment: .trailing) {
                        Color.black.opacity(0.30)
                            .ignoresSafeArea()
                            .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { showEpisodes = false } }
                        episodeSheet
                            .frame(width: min(max(geo.size.width * 0.5, 280), 460))
                            .frame(maxHeight: .infinity)
                            .background(.ultraThinMaterial)
                            .background(Color.black.opacity(0.32))
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
                            )
                            .shadow(color: .black.opacity(0.55), radius: 26, x: -8, y: 8)
                            .padding(.vertical, 12)
                            .padding(.trailing, 10)
                    }
                    .ignoresSafeArea()
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(35)
            }
            if showLiveChannels && request.isLive {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Color.black.opacity(0.32)
                            .ignoresSafeArea()
                            .onTapGesture { closeLiveChannels() }
                        liveChannelSheet
                            .frame(width: min(max(geo.size.width * 0.5, 280), 520))
                            .frame(maxHeight: .infinity)
                            .background(.ultraThinMaterial)
                            .background(Color.black.opacity(0.24))
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
                            )
                            .shadow(color: .black.opacity(0.48), radius: 24, x: 8, y: 5)
                            .padding(.vertical, 12)
                            .padding(.leading, 10)
                    }
                    .ignoresSafeArea()
                }
                .transition(.move(edge: .leading).combined(with: .opacity))
                .zIndex(40)
            }
            if showTracksPanel {
                GeometryReader { geo in
                    ZStack(alignment: .trailing) {
                        Color.black.opacity(0.30)
                            .ignoresSafeArea()
                            .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { showTracksPanel = false } }
                        PlayerTracksPanel(vm: vm) {
                            withAnimation(.easeInOut(duration: 0.2)) { showTracksPanel = false }
                        }
                        .frame(width: min(max(geo.size.width * 0.56, 300), 520))
                        .frame(maxHeight: .infinity)
                        .background(.ultraThinMaterial)
                        .background(Color.black.opacity(0.42))
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
                        )
                        .shadow(color: .black.opacity(0.55), radius: 26, x: -8, y: 8)
                        .padding(.vertical, 12)
                        .padding(.trailing, 10)
                    }
                    .ignoresSafeArea()
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(38)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showEpisodes)
        .animation(.easeInOut(duration: 0.24), value: showLiveChannels)
        .animation(.easeInOut(duration: 0.22), value: showTracksPanel)
        .environment(\.font, AnimeFont.fixed(size: 15))
    }

    private func showCenterToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { centerToast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if centerToast == text {
                withAnimation(.easeIn(duration: 0.2)) { centerToast = nil }
            }
        }
    }

    @ViewBuilder
    private func playerBody(size: CGSize) -> some View {
        ZStack {
            Color.black.ignoresSafeArea()
            playerSurface(size: size)

            // 点击切控制条；滑动调亮度/音量/进度
            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .gesture(
                    SpatialTapGesture()
                        .onEnded { value in
                            if locked {
                                withAnimation(.easeOut(duration: 0.18)) { showUnlockHint.toggle() }
                                return
                            }
                            let centerX = size.width / 2
                            let centerY = size.height / 2
                            let inCenter = abs(value.location.x - centerX) < 110 && abs(value.location.y - centerY) < 100
                            if inCenter {
                                let willPlay = !vm.isPlaying
                                vm.togglePlay()
                                vm.bumpInteraction()
                                showCenterToast(willPlay ? "开始播放" : "已暂停")
                            } else {
                                vm.toggleControls()
                            }
                        }
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 14, coordinateSpace: .local)
                        .onChanged { value in
                            guard !locked else { return }
                            handleDragChanged(value, size: size)
                        }
                        .onEnded { _ in
                            guard !locked else { return }
                            handleDragEnded()
                        }
                )

            if vm.isLoading {
                VStack(spacing: 10) {
                    ProgressView().tint(.white).scaleEffect(1.3)
                    Text(L("正在解析播放地址…"))
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .padding(20)
                .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            if let errorText = vm.errorText {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(AnimeFont.fixed(size: 32))
                        .foregroundStyle(AnimeColor.orange)
                    Text(errorText)
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .lineLimit(4)
                    Button {
                        vm.retry()
                    } label: {
                        Text(L("重试"))
                            .font(AnimeFont.fixed(size: 14))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 26)
                            .padding(.vertical, 9)
                            .background(AnimeColor.blue, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(22)
                .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, 44)
            }

            if hudVisible {
                gestureHUD
                    .transition(.opacity)
            }

            controlsOverlay
                .opacity((vm.controlsVisible && !locked) ? 1 : 0)
                .animation(.easeInOut(duration: 0.2), value: vm.controlsVisible)
                .allowsHitTesting(!locked && vm.controlsVisible)
                .zIndex(5)
        }
        .overlay(alignment: .top) {
            if let centerToast {
                Text(centerToast)
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.68), in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
                    }
                    .padding(.top, 18)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            playerWatermark
                .padding(.top, 10)
                .padding(.trailing, 14)
        }
        .overlay(alignment: .topLeading) {
            if showVideoInfo {
                Group {
                    if let info = vm.videoInfo {
                        videoInfoOverlay(info)
                    } else {
                        Text(L("暂无视频详情"))
                            .font(AnimeFont.fixed(size: 11))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(.black.opacity(0.58), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                            }
                    }
                }
                .padding(.top, 64)
                .padding(.leading, 14)
                .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .trailing) {
            lockEdgeControl
                .padding(.trailing, 14)
        }
        .animation(.easeOut(duration: 0.15), value: hudVisible)
        .statusBarHidden(true)
        .onChange(of: vm.isPortraitVideo) { newValue in
            guard PlayerPrefs.defaultLandscape, !orientationLockedByUser, let isPortrait = newValue else { return }
            applyOrientation(landscape: !isPortrait)
        }
        .onChange(of: vm.currentIndex) { _ in
            orientationLockedByUser = false
        }
        .onAppear {
            // 按设置进入默认横屏或竖屏
            UIDevice.current.isBatteryMonitoringEnabled = true
            MusicPlayerViewModel.shared.pauseForVideo()
            orientationLockedByUser = false
            applyOrientation(landscape: PlayerPrefs.defaultLandscape)
            AnimeSystemVolume.shared.attach()
            if request.saveHistory {
                vm.onSaveProgress = { position, duration, index, completed in
                    library.upsertHistory(WatchRecord(animeId: request.animeId,
                                                  name: request.animeName,
                                                  pic: request.pic,
                                                  sourceName: request.source.name,
                                                  play: request.source.play,
                                                  quality: request.source.quality,
                                                      episode: index,
                                                      position: completed ? max(duration, position) : position,
                                                      duration: duration,
                                                      updatedAt: Date().timeIntervalSince1970,
                                                      siteSubID: request.siteSubID.isEmpty ? nil : request.siteSubID,
                                                      siteKey: request.siteKey.isEmpty ? nil : request.siteKey,
                                                      siteName: request.siteName.isEmpty ? nil : request.siteName))
                }
            }
            vm.start()
        }
        .onDisappear {
            vm.stop()
            // 退出播放器恢复竖屏
            landscape = false
            AnimeOrientation.force(.portrait)
        }
    }

    // MARK: 视频详情悬浮面板

    private func videoInfoOverlay(_ info: VideoTechnicalInfo) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: "info.circle.fill")
                    .font(AnimeFont.fixed(size: 10.5))
                Text(L("视频详情"))
                    .font(AnimeFont.fixed(size: 11))
                    .fontWeight(.bold)
            }
            .foregroundStyle(.white)
            .padding(.bottom, 2)

            infoRow(L("分辨率"), resolutionText(info))
            infoRow(L("大小"), fileSizeText(info.fileSize))
            infoRow(L("格式"), formatText(info.containerFormat))
            infoRow(L("编码"), codecText(info.videoCodec))
            infoRow(L("帧率"), fpsText(info.fps))
            infoRow(L("码率"), bitrateText(info.videoBitrate))
            if !info.audioCodec.isEmpty {
                infoRow(L("音轨"), codecText(info.audioCodec))
            }
            if !info.pixelFormat.isEmpty {
                infoRow(L("像素格式"), info.pixelFormat)
            }
        }
        .font(AnimeFont.fixed(size: 10.5))
        .foregroundStyle(.white.opacity(0.90))
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(.black.opacity(0.58), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(title)
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 46, alignment: .leading)
            Text(value)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private func resolutionText(_ info: VideoTechnicalInfo) -> String {
        guard info.width > 0, info.height > 0 else { return "—" }
        return "\(info.width) × \(info.height)"
    }

    private func fileSizeText(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "—" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var idx = 0
        while value >= 1024 && idx < units.count - 1 {
            value /= 1024
            idx += 1
        }
        return (idx == 0 ? String(format: "%.0f", value) : String(format: "%.2f", value)) + " " + units[idx]
    }

    private func formatText(_ raw: String) -> String {
        let text = raw.lowercased()
        guard !text.isEmpty else { return "—" }
        if text.contains("mp4") || text.contains("mov") || text.contains("m4a") { return "MP4" }
        if text.contains("matroska") || text.contains("webm") { return "MKV / WebM" }
        if text.contains("mpegts") { return "MPEG-TS" }
        if text.contains("flv") { return "FLV" }
        if text.contains("avi") { return "AVI" }
        return raw
    }

    private func codecText(_ raw: String) -> String {
        let text = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "—" }
        if text.contains("h264") || text.contains("avc") { return "H.264 (AVC)" }
        if text.contains("hevc") || text.contains("h265") { return "H.265 (HEVC)" }
        if text.contains("av1") { return "AV1" }
        if text.contains("vp9") { return "VP9" }
        if text.contains("vp8") { return "VP8" }
        if text.contains("aac") { return "AAC" }
        if text.contains("opus") { return "Opus" }
        if text.contains("flac") { return "FLAC" }
        if text.contains("ac3") || text.contains("eac3") { return "AC-3 / E-AC-3" }
        return raw
    }

    private func fpsText(_ fps: Double) -> String {
        guard fps > 0, fps.isFinite else { return "—" }
        return String(format: "%.2f fps", fps)
    }

    private func bitrateText(_ bitrate: Int64) -> String {
        guard bitrate > 0 else { return "—" }
        let mbps = Double(bitrate) / 1_000_000.0
        if mbps >= 1 {
            return String(format: "%.2f Mbps", mbps)
        }
        return String(format: "%.0f kbps", Double(bitrate) / 1000.0)
    }

    private var controlsOverlay: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Button {
                        closePlayer()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(AnimeFont.fixed(size: 17))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(request.isLive ? vm.episodeTitle : request.animeName)
                            .font(AnimeFont.fixed(size: 15))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(request.isLive ? "直播 · " + request.source.name : (request.source.quality.isEmpty ? vm.episodeTitle : vm.episodeTitle + " · " + request.source.quality))
                            .font(AnimeFont.fixed(size: 12))
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background { AnimeGlassCapsuleBackground() }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)

            Spacer()

            // 中央暂停/播放按钮隐藏，仅保留进度条下方的播放控制按钮
            Spacer()

            if request.isLive {
                liveBottomButtons
                .padding(.horizontal, 10)
                .padding(.bottom, 18)
            } else {
                VStack(spacing: 12) {
                    progressSection
                    bottomButtons
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 18)
            }
        }
    }

    private var liveChannelSheet: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("选择频道")
                        .font(AnimeFont.fixed(size: 17))
                        .foregroundStyle(.white)
                    Text("共 \(request.liveChannels.count) 个频道")
                        .font(AnimeFont.fixed(size: 11.5))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Button("关闭") { closeLiveChannels() }
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(AnimeColor.blue)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(request.liveChannels.enumerated()), id: \.offset) { index, ch in
                            let active = index == vm.liveIndex
                            Button {
                                vm.switchLive(to: index)
                                closeLiveChannels()
                            } label: {
                                HStack(spacing: 10) {
                                    Text("\(index + 1)")
                                        .font(AnimeFont.fixed(size: 11))
                                        .foregroundStyle(active ? AnimeColor.blue : Color.white.opacity(0.38))
                                        .frame(width: 26, alignment: .leading)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ch.name)
                                            .font(AnimeFont.fixed(size: 13.5))
                                            .foregroundStyle(active ? AnimeColor.blue : Color.white.opacity(0.9))
                                            .lineLimit(1)
                                        if !ch.group.isEmpty {
                                            Text(ch.group)
                                                .font(AnimeFont.fixed(size: 10.5))
                                                .foregroundStyle(Color.white.opacity(0.45))
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    if active {
                                        Image(systemName: "waveform")
                                            .font(AnimeFont.fixed(size: 13))
                                            .foregroundStyle(AnimeColor.blue)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(active ? AnimeColor.blue.opacity(0.16) : Color.white.opacity(0.07),
                                            in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .id(index)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
                .onAppear {
                    if vm.liveIndex > 0 {
                        DispatchQueue.main.async {
                            proxy.scrollTo(vm.liveIndex, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func closeLiveChannels() {
        withAnimation(.easeInOut(duration: 0.24)) { showLiveChannels = false }
    }

    private var liveBottomButtons: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.24)) { showLiveChannels = true }
                vm.bumpInteraction()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "list.bullet")
                        .font(AnimeFont.fixed(size: 13))
                    Text("选择频道")
                        .font(AnimeFont.fixed(size: 12))
                    Text("\(vm.liveIndex + 1)/\(max(request.liveChannels.count, 1))")
                        .font(AnimeFont.fixed(size: 10.5))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(.white.opacity(0.16), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(request.liveChannels.isEmpty)

            Spacer(minLength: 0)
            Menu {
                ForEach(0..<4, id: \.self) { idx in
                    Button {
                        selectAspect(idx)
                    } label: {
                        if aspectMode == idx {
                            Label(aspectLabel(idx), systemImage: "checkmark")
                        } else {
                            Text(aspectLabel(idx))
                        }
                    }
                }
            } label: {
                Text(aspectLabel(aspectMode))
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .frame(height: 32)
                    .background(.white.opacity(0.16), in: Capsule())
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showTracksPanel = true }
                vm.bumpInteraction()
            } label: {
                Image(systemName: "captions.bubble")
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 32)
                    .background(.white.opacity(0.16), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("字幕与音轨"))

            AnimeAirPlayButton()
                .frame(width: 36, height: 32)
                .background(.white.opacity(0.16), in: Capsule())

            Button {
                toggleOrientation()
            } label: {
                Image(systemName: landscape ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 32)
                    .background(.white.opacity(0.16), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                Text(request.animeName)
                    .font(AnimeFont.playerTitle(request.animeName, size: 26))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .shadow(color: .black.opacity(0.55), radius: 6, x: 0, y: 2)
                Spacer(minLength: 0)
                playerStatusCluster
            }
            .padding(.horizontal, 4)

            HStack(spacing: 10) {
                Text(timeText(scrubbing ? scrubValue : vm.currentTime))
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.82))
                    .frame(minWidth: 42, alignment: .leading)

                AnimeSeekBar(value: scrubbing ? scrubValue : vm.currentTime,
                             total: max(vm.duration, 0.01)) { editing in
                    if editing {
                        scrubbing = true
                        scrubValue = vm.currentTime
                    } else {
                        vm.seek(to: scrubValue)
                        scrubbing = false
                        vm.bumpInteraction()
                    }
                } onChanged: { newValue in
                    scrubValue = newValue
                    vm.bumpInteraction()
                }

                Text(timeText(vm.duration))
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.82))
                    .frame(minWidth: 42, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background { AnimeGlassCapsuleBackground() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var bottomButtons: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                Button {
                    vm.previousEpisode()
                    vm.bumpInteraction()
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(AnimeFont.fixed(size: 19))
                        .foregroundStyle(vm.hasPrevious ? .white : .white.opacity(0.3))
                        .frame(width: 42, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!vm.hasPrevious)

                Button {
                    vm.togglePlay()
                    vm.bumpInteraction()
                } label: {
                    Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                        .font(AnimeFont.fixed(size: 21))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    vm.nextEpisode()
                    vm.bumpInteraction()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(AnimeFont.fixed(size: 19))
                        .foregroundStyle(vm.hasNext ? .white : .white.opacity(0.3))
                        .frame(width: 42, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!vm.hasNext)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
            .background { AnimeGlassCapsuleBackground() }

            Spacer(minLength: 4)

            HStack(spacing: 0) {
                Menu {
                    ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { value in
                        Button {
                            vm.setSpeed(value)
                            vm.bumpInteraction()
                        } label: {
                            if abs(vm.speed - value) < 0.01 {
                                Label(speedText(value), systemImage: "checkmark")
                            } else {
                                Text(speedText(value))
                            }
                        }
                    }
                } label: {
                    Image(systemName: "speedometer")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 42)
                        .contentShape(Rectangle())
                }

                Button {
                    showVideoInfo.toggle()
                    vm.bumpInteraction()
                } label: {
                    Image(systemName: "info.circle")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(showVideoInfo ? .white : .white.opacity(0.75))
                        .frame(width: 40, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("视频详情显示"))

                Menu {
                    ForEach(0..<4, id: \.self) { idx in
                        Button {
                            selectAspect(idx)
                        } label: {
                            if aspectMode == idx {
                                Label(aspectLabel(idx), systemImage: "checkmark")
                            } else {
                                Text(aspectLabel(idx))
                            }
                        }
                    }
                } label: {
                    Image(systemName: "aspectratio")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 42)
                        .contentShape(Rectangle())
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showTracksPanel = true }
                    vm.bumpInteraction()
                } label: {
                    Image(systemName: "captions.bubble")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("字幕与音轨"))

                Button {
                    showEpisodes = true
                    vm.bumpInteraction()
                } label: {
                    Image(systemName: "list.bullet")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                AnimeAirPlayButton()
                    .frame(width: 40, height: 42)
                    .contentShape(Rectangle())

                Button {
                    toggleOrientation()
                } label: {
                    Image(systemName: landscape ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background { AnimeGlassCapsuleBackground() }
        }
    }

    private var episodeSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("选集"))
                        .font(AnimeFont.fixed(size: 18))
                        .foregroundStyle(.white)
                    Text(request.source.name + " · " + "\(request.source.episodes.count)" + " 集")
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(.white.opacity(0.58))
                }
                Spacer()
                Button(L("关闭")) { withAnimation(.easeInOut(duration: 0.2)) { showEpisodes = false } }
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(AnimeColor.blue)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)

            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8)], spacing: 8) {
                    ForEach(Array(request.source.episodes.enumerated()), id: \.offset) { index, ep in
                        let active = index == vm.currentIndex
                        Button {
                            vm.playEpisode(at: index)
                            withAnimation(.easeInOut(duration: 0.2)) { showEpisodes = false }
                        } label: {
                            Text(ep)
                                .font(AnimeFont.fixed(size: 12))
                                .foregroundStyle(active ? .white : Color.white.opacity(0.86))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(active ? AnimeColor.blue : Color.white.opacity(0.09),
                                            in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: 比例 / 画面

    private func aspectLabel(_ mode: Int) -> String {
        switch mode {
        case 1: return "填充"
        case 2: return "16:9"
        case 3: return "4:3"
        default: return "适应"
        }
    }

    private func aspectRatioForMode(_ mode: Int) -> CGFloat? {
        switch mode {
        case 2: return 16.0 / 9.0
        case 3: return 4.0 / 3.0
        default: return nil
        }
    }

    private func selectAspect(_ idx: Int) {
        guard aspectMode != idx else {
            vm.bumpInteraction()
            vm.reapplyAspect()
            showCenterToast("画面比例：" + aspectLabel(idx))
            return
        }
        aspectMode = idx
        vm.bumpInteraction()
        showCenterToast("画面比例：" + aspectLabel(idx))
    }

    /// 始终使用同一个 MPVVideoSurface 实例，只改 frame：
    /// 避免 if/else 切换导致 UIViewController 被销毁重建、Metal 图层换宿主后画面比例不更新。
    private func playerSurface(size: CGSize) -> some View {
        GeometryReader { geo in
            let ratio = aspectRatioForMode(aspectMode)
            let w: CGFloat = ratio.map { min(geo.size.width, geo.size.height * $0) } ?? geo.size.width
            let h: CGFloat = ratio.map { w / $0 } ?? geo.size.height
            MPVVideoSurface(engine: vm.mpv, aspectMode: aspectMode)
                .frame(width: w, height: h)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .ignoresSafeArea()
    }

    // MARK: 右侧中间锁屏按钮

    @ViewBuilder
    private var lockEdgeControl: some View {
        if locked {
            if showUnlockHint {
                Button {
                    locked = false
                    showUnlockHint = false
                    vm.bumpInteraction()
                } label: {
                    Image(systemName: "lock.fill")
                        .font(AnimeFont.fixed(size: 17))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassCompat(in: Circle())
                .transition(.opacity)
            }
        } else if vm.controlsVisible {
            Button {
                locked = true
                showUnlockHint = false
                vm.bumpInteraction()
            } label: {
                Image(systemName: "lock.open.fill")
                    .font(AnimeFont.fixed(size: 16))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassCompat(in: Circle())
            .transition(.opacity)
        }
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func speedText(_ value: Double) -> String {
        if value == 1.0 { return "1x" }
        if value == 0.5 { return "0.5x" }
        if value == 0.75 { return "0.75x" }
        if value == 1.25 { return "1.25x" }
        if value == 1.5 { return "1.5x" }
        return "\(String(format: "%.1f", value))x"
    }
}

extension AnimePlayerView {
    private var gestureHUD: some View {
        VStack(spacing: 7) {
            Image(systemName: hudIcon)
                .font(AnimeFont.fixed(size: 22))
                .foregroundStyle(.white)
            if hudKind == .seek {
                Text("\(timeText(hudSeekTime)) / \(timeText(vm.duration))")
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white)
            } else {
                Text(hudKind == .brightness ? "亮度" : "音量")
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(.white.opacity(0.7))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.25)).frame(width: 110, height: 4)
                    Capsule().fill(Color.white).frame(width: max(4, 110 * hudValue), height: 4)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }

    private var hudIcon: String {
        switch hudKind {
        case .seek: return "clock.arrow.circlepath"
        case .brightness: return "sun.max.fill"
        case .volume: return "speaker.wave.2.fill"
        default: return "circle"
        }
    }

    private func handleDragChanged(_ value: DragGesture.Value, size: CGSize) {
        if dragIgnored { return }
        if dragKind == .none {
            let dx = abs(value.translation.width)
            let dy = abs(value.translation.height)
            if dx > dy {
                // 直播不支持拖动进度
                if request.isLive { dragIgnored = true; return }
                dragKind = .seek
                dragStartTime = vm.currentTime
                dragPreviewTime = vm.currentTime
                hudSeekTime = vm.currentTime
                hudValue = vm.duration > 0 ? vm.currentTime / vm.duration : 0
            } else if value.startLocation.x < size.width / 2 {
                dragKind = .brightness
                dragStartValue = Double(UIScreen.main.brightness)
                hudValue = dragStartValue
            } else {
                dragKind = .volume
                AnimeSystemVolume.shared.attach()
                dragStartValue = Double(AnimeSystemVolume.shared.volume)
                hudValue = dragStartValue
            }
            hudKind = dragKind
            hudVisible = true
            vm.bumpInteraction()
        }

        switch dragKind {
        case .seek:
            let span = min(max(vm.duration * 0.3, 60), 300)
            let delta = Double(value.translation.width / max(size.width, 1)) * span
            dragPreviewTime = min(max(dragStartTime + delta, 0), max(vm.duration, 0))
            hudSeekTime = dragPreviewTime
            hudValue = vm.duration > 0 ? dragPreviewTime / vm.duration : 0
            vm.currentTime = dragPreviewTime
        case .brightness:
            let delta = Double(-value.translation.height / max(size.height, 1)) * 1.0
            let v = min(max(dragStartValue + delta, 0), 1)
            UIScreen.main.brightness = CGFloat(v)
            hudValue = v
            hudVisible = true
        case .volume:
            let delta = Double(-value.translation.height / max(size.height, 1)) * 1.0
            let v = min(max(dragStartValue + delta, 0), 1)
            AnimeSystemVolume.shared.set(Float(v))
            hudValue = v
            hudVisible = true
        case .none:
            break
        }
    }

    private func handleDragEnded() {
        if dragIgnored {
            dragIgnored = false
            return
        }
        if dragKind == .seek {
            vm.seek(to: dragPreviewTime)
        }
        dragKind = .none
        vm.bumpInteraction()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            if self.dragKind == .none {
                withAnimation(.easeOut(duration: 0.2)) { hudVisible = false }
            }
        }
    }
}

// MARK: - 系统音量控制（隐藏 MPVolumeView）

final class AnimeSystemVolume {
    static let shared = AnimeSystemVolume()

    private let volumeView = MPVolumeView(frame: CGRect(x: -3000, y: -3000, width: 10, height: 10))

    private var slider: UISlider? {
        volumeView.subviews.compactMap { $0 as? UISlider }.first
    }

    func attach() {
        guard volumeView.superview == nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.volumeView.superview == nil else { return }
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
               let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first {
                window.addSubview(self.volumeView)
            }
        }
    }

    var volume: Float {
        AVAudioSession.sharedInstance().outputVolume
    }

    func set(_ value: Float) {
        attach()
        slider?.setValue(min(max(value, 0), 1), animated: false)
    }
}

extension AnimePlayerView {
    /// 右上角状态信息：当前时间 + 电池电量（替代被隐藏的系统状态栏）
    private var playerStatusCluster: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 5) {
                Text(Self.playerClockFormatter.string(from: context.date))
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                if let percent = batteryPercentText {
                    Text(percent)
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.92))
                }
                Image(systemName: batterySymbolName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
            }
            .shadow(color: .black.opacity(0.6), radius: 3, x: 0, y: 1)
            .allowsHitTesting(false)
        }
    }

    private var batteryPercentText: String? {
        let level = UIDevice.current.batteryLevel
        guard level >= 0 else { return nil }
        return "\(Int((level * 100).rounded()))%"
    }

    private var batterySymbolName: String {
        let device = UIDevice.current
        let level = device.batteryLevel
        if device.batteryState == .charging || device.batteryState == .full {
            return "battery.100.bolt"
        }
        guard level >= 0 else { return "battery.50" }
        if level >= 0.875 { return "battery.100" }
        if level >= 0.625 { return "battery.75" }
        if level >= 0.375 { return "battery.50" }
        if level >= 0.125 { return "battery.25" }
        return "battery.0"
    }

    /// 右上角 Greasy TV 水印（爱奇艺风格：绿色播放标识 + 白色粗体字，始终显示）
    private var playerWatermark: some View {
        Image("GreasyTVLogo")
            .resizable()
            .scaledToFit()
            .frame(height: 52)
            .opacity(0.98)
            .shadow(color: Color.black.opacity(0.55), radius: 4, x: 0, y: 1.5)
            .allowsHitTesting(false)
    }
}

/// AirPlay 投屏按钮（系统 AVRoutePickerView，点开选择 Apple TV / AirPlay 设备）
struct AnimeAirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = .white
        view.backgroundColor = .clear
        view.prioritizesVideoDevices = true
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = .white
        uiView.activeTintColor = .white
    }
}

// MARK: - 可拖动进度条

struct AnimeSeekBar: View {
    let value: Double
    let total: Double
    let onEditingChanged: (Bool) -> Void
    let onChanged: (Double) -> Void

    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let ratio = min(1, max(0, value / max(total, 0.01)))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(height: 4)
                Capsule()
                    .fill(AnimeColor.blue)
                    .frame(width: width * ratio, height: 4)
                Circle()
                    .fill(Color.white)
                    .frame(width: dragging ? 16 : 12, height: dragging ? 16 : 12)
                    .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 2)
                    .offset(x: width * ratio - (dragging ? 8 : 6))
                    .animation(.easeOut(duration: 0.12), value: dragging)
            }
            .frame(height: 30)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let x = min(max(gesture.location.x, 0), width)
                        if !dragging {
                            dragging = true
                            onEditingChanged(true)
                        }
                        onChanged(Double(x / width) * total)
                    }
                    .onEnded { _ in
                        dragging = false
                        onEditingChanged(false)
                    }
            )
        }
        .frame(height: 30)
    }
}

/// 系统分享面板（音乐播放页用于分享歌曲信息）
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
