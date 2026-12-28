import SwiftUI
import UIKit
import AVFoundation
import KSPlayer

// MARK: - KSPlayer 控制器（KSMEPlayer / FFmpeg 内核）

final class KSPlayerController: NSObject, ObservableObject, KSPlayerLayerDelegate {
    let layer: KSPlayerLayer
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var isLoading = true
    @Published var errorText: String?
    @Published var speed: Double = 1.0
    @Published var aspectMode: Int = 0

    var onError: (() -> Void)?
    private var didReportError = false

    init(url: URL, headers: [String: String]) {
        // 只有 AVPlayer 无法播放或解码失败时才进入本播放器，固定使用 FFmpeg 内核 KSMEPlayer
        KSOptions.firstPlayerType = KSMEPlayer.self
        KSOptions.secondPlayerType = KSMEPlayer.self
        let options = KSOptions()
        options.registerRemoteControll = false
        if let ua = headers["User-Agent"], !ua.isEmpty {
            options.userAgent = ua
        }
        if let referer = headers["Referer"], !referer.isEmpty {
            options.referer = referer
        }
        if !headers.isEmpty {
            options.appendHeader(headers)
        }
        layer = KSPlayerLayer(url: url, isAutoPlay: true, options: options, delegate: nil)
        super.init()
        layer.delegate = self
    }

    func togglePlay() {
        if layer.state.isPlaying {
            layer.pause()
            isPlaying = false
        } else {
            layer.play()
            isPlaying = true
        }
    }

    func seek(to seconds: Double) {
        guard seconds.isFinite else { return }
        let target = max(0, seconds)
        currentTime = target
        layer.seek(time: target, autoPlay: true) { _ in }
    }

    func setSpeed(_ value: Double) {
        speed = value
        layer.player.playbackRate = Float(value)
    }

    func setAspectMode(_ mode: Int) {
        aspectMode = mode
        layer.player.contentMode = mode == 1 ? .scaleAspectFill : .scaleAspectFit
    }

    func stop() {
        layer.delegate = nil
        layer.stop()
    }

    // MARK: KSPlayerLayerDelegate

    func player(layer: KSPlayerLayer, state: KSPlayerState) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch state {
            case .readyToPlay, .bufferFinished:
                self.isLoading = false
                self.isPlaying = true
            case .buffering:
                self.isLoading = true
            case .paused:
                self.isPlaying = false
            case .playedToTheEnd:
                self.isPlaying = false
            case .error:
                self.isLoading = false
                self.isPlaying = false
                self.reportError("KSPlayer 解码失败")
            default:
                break
            }
        }
    }

    func player(layer: KSPlayerLayer, currentTime: TimeInterval, totalTime: TimeInterval) {
        DispatchQueue.main.async { [weak self] in
            self?.currentTime = currentTime
            if totalTime > 0 { self?.duration = totalTime }
        }
    }

    func player(layer: KSPlayerLayer, finish error: Error?) {
        if let error {
            DispatchQueue.main.async { [weak self] in
                self?.reportError(error.localizedDescription)
            }
        }
    }

    func player(layer: KSPlayerLayer, bufferedCount: Int, consumeTime: TimeInterval) {}

    private func reportError(_ message: String) {
        guard !didReportError else { return }
        didReportError = true
        errorText = message
        onError?()
    }
}

// MARK: - 视频画面承载

struct KSPlayerSurface: UIViewRepresentable {
    let controller: KSPlayerController

    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        host.backgroundColor = .black
        attachPlayerView(to: host)
        return host
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        attachPlayerView(to: uiView)
    }

    private func attachPlayerView(to host: UIView) {
        guard let v = controller.layer.player.view else { return }
        if v.superview !== host {
            v.removeFromSuperview()
            v.translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(v)
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                v.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                v.topAnchor.constraint(equalTo: host.topAnchor),
                v.bottomAnchor.constraint(equalTo: host.bottomAnchor)
            ])
        }
    }
}

// MARK: - KSPlayer 播放页面（AVPlayer 无法播放时的首选回退，失败时再转 VLC）

struct KSPlayerScreen: View {
    let request: VLCPlaybackRequest
    var onProgress: (Double, Double) -> Void
    var onClose: () -> Void
    var onFallbackToVLC: () -> Void
    var onSelectEpisode: ((Int) -> Void)?

    @StateObject private var controller: KSPlayerController
    @State private var showControls = true
    @State private var lastInteraction = Date()
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0
    @State private var landscape = true

    private let hideTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    init(request: VLCPlaybackRequest,
         onProgress: @escaping (Double, Double) -> Void,
         onClose: @escaping () -> Void,
         onFallbackToVLC: @escaping () -> Void,
         onSelectEpisode: ((Int) -> Void)? = nil) {
        self.request = request
        self.onProgress = onProgress
        self.onClose = onClose
        self.onFallbackToVLC = onFallbackToVLC
        self.onSelectEpisode = onSelectEpisode
        let url = URL(string: request.url) ?? URL(string: "about:blank")!
        _controller = StateObject(wrappedValue: KSPlayerController(url: url, headers: request.headers))
    }

    private var hasEpisodes: Bool {
        request.episodes.count > 1 && onSelectEpisode != nil
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            KSPlayerSurface(controller: controller)
                .ignoresSafeArea()

            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .onTapGesture { toggleControls() }

            if controller.isLoading && controller.errorText == nil {
                VStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text("KSPlayer 正在加载…")
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }

            if let error = controller.errorText {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(AnimeFont.fixed(size: 30))
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text("正在切换到 VLC 备用播放器…")
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .padding(20)
                .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
            }

            controlsOverlay
                .opacity(showControls ? 1 : 0)
                .animation(.easeInOut(duration: 0.2), value: showControls)
                .allowsHitTesting(showControls)
        }
        .statusBarHidden(true)
        .onReceive(hideTimer) { _ in autoHideTick() }
        .onChange(of: controller.currentTime) { t in
            onProgress(t, controller.duration)
        }
        .onAppear {
            controller.onError = onFallbackToVLC
            MusicPlayerViewModel.shared.pauseForVideo()
            landscape = true
            AnimeAppDelegate.orientationLock = .landscapeRight
            AnimeOrientation.force(.landscapeRight)
            bump()
        }
        .onDisappear {
            controller.stop()
        }
    }

    private var controlsOverlay: some View {
        VStack(spacing: 0) {
            topBar
                .background(
                    LinearGradient(colors: [Color.black.opacity(0.65), Color.clear],
                                   startPoint: .top, endPoint: .bottom)
                )
            Spacer(minLength: 0)
            bottomPanel
                .background(
                    LinearGradient(colors: [Color.clear, Color.black.opacity(0.75)],
                                   startPoint: .top, endPoint: .bottom)
                )
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    controller.stop()
                    onClose()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(AnimeFont.fixed(size: 17))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    Text(request.title)
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if hasEpisodes {
                        Text("\(request.currentIndex + 1)/\(request.episodes.count)")
                            .font(AnimeFont.fixed(size: 11))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background { AnimeGlassCapsuleBackground() }

            Text("KSPlayer 解码")
                .font(AnimeFont.fixed(size: 10))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.14), in: Capsule())

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var bottomPanel: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(fmtTime(scrubbing ? scrubValue : controller.currentTime))
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.82))
                    .frame(minWidth: 42, alignment: .leading)

                AnimeSeekBar(value: scrubbing ? scrubValue : controller.currentTime,
                             total: max(controller.duration, 0.01)) { editing in
                    if editing {
                        scrubbing = true
                        scrubValue = controller.currentTime
                        bump()
                    } else {
                        scrubbing = false
                        controller.seek(to: scrubValue)
                        bump()
                    }
                } onChanged: { newValue in
                    scrubValue = newValue
                    bump()
                }

                Text(fmtTime(controller.duration))
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.82))
                    .frame(minWidth: 42, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background { AnimeGlassCapsuleBackground() }

            HStack(spacing: 10) {
                HStack(spacing: 2) {
                    if hasEpisodes {
                        Button { switchEpisode(request.currentIndex - 1) } label: {
                            Image(systemName: "backward.end.fill")
                                .font(AnimeFont.fixed(size: 19))
                                .foregroundStyle(request.currentIndex > 0 ? .white : .white.opacity(0.3))
                                .frame(width: 42, height: 40)
                        }
                        .buttonStyle(.plain)
                        .disabled(request.currentIndex <= 0)
                    }

                    Button {
                        controller.togglePlay()
                        bump()
                    } label: {
                        Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                            .font(AnimeFont.fixed(size: 21))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 40)
                    }
                    .buttonStyle(.plain)

                    if hasEpisodes {
                        Button { switchEpisode(request.currentIndex + 1) } label: {
                            Image(systemName: "forward.end.fill")
                                .font(AnimeFont.fixed(size: 19))
                                .foregroundStyle(request.currentIndex + 1 < request.episodes.count ? .white : .white.opacity(0.3))
                                .frame(width: 42, height: 40)
                        }
                        .buttonStyle(.plain)
                        .disabled(request.currentIndex + 1 >= request.episodes.count)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background { AnimeGlassCapsuleBackground() }

                Spacer(minLength: 6)

                HStack(spacing: 3) {
                    Menu {
                        ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { value in
                            Button {
                                controller.setSpeed(value)
                                bump()
                            } label: {
                                if abs(controller.speed - value) < 0.01 {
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
                            .frame(width: 34, height: 34)
                    }

                    Menu {
                        ForEach(0..<2, id: \.self) { idx in
                            Button {
                                controller.setAspectMode(idx)
                                bump()
                            } label: {
                                if controller.aspectMode == idx {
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
                            .frame(width: 34, height: 34)
                    }

                    Button {
                        landscape.toggle()
                        AnimeAppDelegate.orientationLock = landscape ? .landscapeRight : .portrait
                        AnimeOrientation.force(landscape ? .landscapeRight : .portrait)
                        bump()
                    } label: {
                        Image(systemName: landscape ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(AnimeFont.fixed(size: 15))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background { AnimeGlassCapsuleBackground() }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }

    private func switchEpisode(_ index: Int) {
        guard request.episodes.indices.contains(index) else { return }
        controller.stop()
        onSelectEpisode?(index)
    }

    private func toggleControls() {
        withAnimation(.easeInOut(duration: 0.18)) {
            showControls.toggle()
        }
        lastInteraction = Date()
    }

    private func bump() {
        lastInteraction = Date()
        if !showControls {
            withAnimation(.easeInOut(duration: 0.18)) { showControls = true }
        }
    }

    private func autoHideTick() {
        guard controller.isPlaying, showControls, !scrubbing else { return }
        if Date().timeIntervalSince(lastInteraction) > 3.5 {
            withAnimation(.easeInOut(duration: 0.2)) { showControls = false }
        }
    }

    private func speedText(_ value: Double) -> String {
        if abs(value - round(value)) < 0.01 { return "\(Int(round(value)))x" }
        return String(format: "%.2gx", value)
    }

    private func aspectLabel(_ mode: Int) -> String {
        switch mode {
        case 1: return "铺满屏幕"
        default: return "适应屏幕"
        }
    }

    private func fmtTime(_ sec: Double) -> String {
        guard sec.isFinite, sec >= 0 else { return "00:00" }
        let total = Int(sec)
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
