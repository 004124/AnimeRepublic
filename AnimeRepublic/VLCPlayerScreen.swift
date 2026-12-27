import SwiftUI
import UIKit
import MobileVLCKit

struct VLCPlaybackRequest: Identifiable, Equatable {
    let id = UUID()
    let url: String
    let title: String
    let headers: [String: String]
    var episodes: [String] = []
    var currentIndex: Int = 0
    var isLive: Bool = false
}

final class VLCPlayerController: ObservableObject {
    let player = VLCMediaPlayer()
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var speed: Double = 1.0
    @Published var aspectMode: Int = 0
    @Published var errorText: String?
    weak var drawableView: UIView?
    private var timer: Timer?
    private var started = false

    init(url: URL, headers: [String: String]) {
        let media = VLCMedia(url: url)
        if let ua = headers["User-Agent"], !ua.isEmpty {
            media.addOption(":http-user-agent=\(ua)")
        }
        if let referer = headers["Referer"], !referer.isEmpty {
            media.addOption(":http-referrer=\(referer)")
        }
        media.addOption(":network-caching=1500")
        player.media = media
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    deinit {
        timer?.invalidate()
        player.stop()
    }

    func attach(_ view: UIView) {
        drawableView = view
        player.drawable = view
        if !started {
            started = true
            player.play()
            isPlaying = true
            applySpeed()
            applyAspect()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.applyAspect()
            }
        }
    }

    func togglePlay() {
        if player.isPlaying {
            player.pause()
            isPlaying = false
        } else {
            let total = effectiveDuration
            if total > 0 && currentTime >= total - 0.5 {
                player.position = 0
                currentTime = 0
            }
            player.play()
            isPlaying = true
            applySpeed()
        }
    }

    func seek(to seconds: Double) {
        let total = effectiveDuration
        guard total > 0 else { return }
        let pos = max(0, min(1, seconds / total))
        player.position = Float(pos)
        currentTime = seconds
    }

    func setSpeed(_ value: Double) {
        speed = value
        applySpeed()
    }

    func setAspectMode(_ mode: Int) {
        aspectMode = mode
        applyAspect()
    }

    func layoutDidChange() {
        if aspectMode == 1 { applyAspect() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player.stop()
        isPlaying = false
        player.drawable = nil
        drawableView = nil
    }

    private var effectiveDuration: Double {
        if duration > 0 && duration.isFinite { return duration }
        let len = Double(player.media?.length.intValue ?? 0) / 1000.0
        return len > 0 && len.isFinite ? len : 0
    }

    private func applySpeed() {
        player.rate = Float(speed)
    }

    private func vlcSet(_ selectorName: String, _ value: Any?) {
        let sel = NSSelectorFromString(selectorName)
        if player.responds(to: sel) {
            player.perform(sel, with: value)
        }
    }

    private func applyAspect() {
        switch aspectMode {
        case 1:
            // 填充：按当前画面容器的宽高比裁切视频，铺满屏幕且不拉伸
            vlcSet("setVideoAspectRatio:", nil)
            if let v = drawableView, v.bounds.width > 1, v.bounds.height > 1 {
                vlcSet("setVideoCropGeometry:", "\(Int(v.bounds.width.rounded())):\(Int(v.bounds.height.rounded()))")
            } else {
                vlcSet("setVideoCropGeometry:", "16:9")
            }
        case 2:
            vlcSet("setVideoCropGeometry:", nil)
            vlcSet("setVideoAspectRatio:", "16:9")
        case 3:
            vlcSet("setVideoCropGeometry:", nil)
            vlcSet("setVideoAspectRatio:", "4:3")
        default:
            vlcSet("setVideoCropGeometry:", nil)
            vlcSet("setVideoAspectRatio:", nil)
        }
    }

    private func tick() {
        isPlaying = player.isPlaying
        let t = Double(player.time.intValue) / 1000.0
        if t >= 0 && t.isFinite { currentTime = t }
        let d = Double(player.media?.length.intValue ?? 0) / 1000.0
        if d > 0 && d.isFinite { duration = d }
    }
}

final class VLCVideoHostView: UIView {
    weak var controller: VLCPlayerController?

    override func layoutSubviews() {
        super.layoutSubviews()
        controller?.layoutDidChange()
    }
}

struct VLCVideoContainer: UIViewRepresentable {
    let controller: VLCPlayerController

    func makeUIView(context: Context) -> VLCVideoHostView {
        let view = VLCVideoHostView()
        view.backgroundColor = .black
        view.controller = controller
        controller.attach(view)
        return view
    }

    func updateUIView(_ uiView: VLCVideoHostView, context: Context) {}
}

struct VLCPlayerScreen: View {
    let request: VLCPlaybackRequest
    var onProgress: (Double, Double) -> Void
    var onClose: () -> Void
    var onSelectEpisode: ((Int) -> Void)?

    @StateObject private var controller: VLCPlayerController
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var showControls = true
    @State private var lastInteraction = Date()
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0
    @State private var showEpisodes = false
    @State private var landscape = true

    private let hideTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    init(request: VLCPlaybackRequest,
         onProgress: @escaping (Double, Double) -> Void,
         onClose: @escaping () -> Void,
         onSelectEpisode: ((Int) -> Void)? = nil) {
        self.request = request
        self.onProgress = onProgress
        self.onClose = onClose
        self.onSelectEpisode = onSelectEpisode
        let url = URL(string: request.url) ?? URL(string: "about:blank")!
        _controller = StateObject(wrappedValue: VLCPlayerController(url: url, headers: request.headers))
    }

    private var hasEpisodes: Bool {
        request.episodes.count > 1 && onSelectEpisode != nil
    }

    private var resolutionBadge: String {
        PlayerPrefs.showResolution ? PlayerPrefs.resolutionLabel(url: request.url) : ""
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VLCVideoContainer(controller: controller)
                .ignoresSafeArea()

            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .onTapGesture { toggleControls() }

            if let error = controller.errorText {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(20)
                .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
            }

            controlsOverlay
                .opacity(showControls ? 1 : 0)
                .animation(.easeInOut(duration: 0.2), value: showControls)
                .allowsHitTesting(showControls)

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
                .zIndex(25)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showEpisodes)
        .overlay(alignment: .topTrailing) {
            Image("GreasyTVLogo")
                .resizable()
                .scaledToFit()
                .frame(height: 52)
                .opacity(0.98)
                .shadow(color: Color.black.opacity(0.55), radius: 4, x: 0, y: 1.5)
                .padding(.top, 10)
                .padding(.trailing, 14)
                .allowsHitTesting(false)
        }
        .statusBarHidden(true)
        .onReceive(hideTimer) { _ in autoHideTick() }
        .onChange(of: controller.currentTime) { t in
            onProgress(t, controller.duration)
        }
        .onAppear {
            landscape = true
            AnimeAppDelegate.orientationLock = .landscapeRight
            AnimeOrientation.force(.landscapeRight)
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
            Button {
                controller.stop()
                onClose()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .contentShape(Circle())
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(request.title)
                        .font(AnimeFont.s(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if hasEpisodes {
                        Text(episodeTitle + " · " + "\(request.currentIndex + 1)/\(request.episodes.count)")
                            .font(AnimeFont.s(size: 11))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
            Text("VLC 解码")
                .font(AnimeFont.s(size: 10, weight: .semibold))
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
            VStack(alignment: .trailing, spacing: 5) {
                if !resolutionBadge.isEmpty {
                    Text(resolutionBadge)
                        .font(AnimeFont.s(size: 10.5, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Color.white, in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(Color.black.opacity(0.08), lineWidth: 0.7)
                        }
                        .padding(.trailing, 14)
                }

                HStack(spacing: 10) {
                    Text(fmtTime(scrubbing ? scrubValue : controller.currentTime))
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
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
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.82))
                        .frame(minWidth: 42, alignment: .trailing)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background { AnimeGlassCapsuleBackground() }
            }

            HStack(spacing: 10) {
                GlassEffectContainer(spacing: 6) {
                    HStack(spacing: 6) {
                        if hasEpisodes {
                            Button { switchEpisode(request.currentIndex - 1) } label: {
                                Image(systemName: "backward.end.fill")
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(request.currentIndex > 0 ? .white : .white.opacity(0.3))
                                    .frame(width: 42, height: 42)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.glass)
                            .buttonBorderShape(.circle)
                            .disabled(request.currentIndex <= 0)
                        }

                        Button {
                            controller.togglePlay()
                            bump()
                        } label: {
                            Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 21, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 46, height: 46)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)

                        if hasEpisodes {
                            Button { switchEpisode(request.currentIndex + 1) } label: {
                                Image(systemName: "forward.end.fill")
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(request.currentIndex + 1 < request.episodes.count ? .white : .white.opacity(0.3))
                                    .frame(width: 42, height: 42)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.glass)
                            .buttonBorderShape(.circle)
                            .disabled(request.currentIndex + 1 >= request.episodes.count)
                        }
                    }
                }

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
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                    }

                    Menu {
                        ForEach(0..<4, id: \.self) { idx in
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
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                    }

                    if hasEpisodes {
                        Button {
                            showEpisodes = true
                            bump()
                        } label: {
                            Image(systemName: "list.bullet")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        landscape.toggle()
                        AnimeAppDelegate.orientationLock = landscape ? .landscapeRight : .portrait
                        AnimeOrientation.force(landscape ? .landscapeRight : .portrait)
                        bump()
                    } label: {
                        Image(systemName: landscape ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 15, weight: .semibold))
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
        .padding(.bottom, 18)
    }

    private var episodeSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("选集"))
                        .font(AnimeFont.s(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                    Text("\(request.episodes.count) 集")
                        .font(AnimeFont.s(size: 12))
                        .foregroundStyle(.white.opacity(0.58))
                }
                Spacer()
                Button(L("关闭")) { withAnimation(.easeInOut(duration: 0.2)) { showEpisodes = false } }
                    .font(AnimeFont.s(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8)], spacing: 8) {
                        ForEach(Array(request.episodes.enumerated()), id: \.offset) { index, ep in
                            let active = index == request.currentIndex
                            Button {
                                switchEpisode(index)
                            } label: {
                                Text(ep)
                                    .font(AnimeFont.s(size: 12, weight: active ? .bold : .medium))
                                    .foregroundStyle(active ? .white : Color.white.opacity(0.86))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 40)
                                    .background(active ? AnimeColor.blue : Color.white.opacity(0.09),
                                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .id(index)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
                .onAppear {
                    if request.currentIndex > 0 {
                        DispatchQueue.main.async {
                            proxy.scrollTo(request.currentIndex, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var episodeTitle: String {
        request.episodes.indices.contains(request.currentIndex)
            ? request.episodes[request.currentIndex]
            : "第 \(request.currentIndex + 1) 集"
    }

    private func switchEpisode(_ index: Int) {
        guard request.episodes.indices.contains(index), index != request.currentIndex else { return }
        showEpisodes = false
        bump()
        controller.stop()
        onSelectEpisode?(index)
    }

    private func bump() {
        lastInteraction = Date()
        if !showControls {
            withAnimation(.easeInOut(duration: 0.18)) { showControls = true }
        }
    }

    private func toggleControls() {
        withAnimation(.easeInOut(duration: 0.18)) {
            showControls.toggle()
            lastInteraction = Date()
        }
    }

    private func autoHideTick() {
        guard showControls, controller.isPlaying, !scrubbing, !showEpisodes else { return }
        if Date().timeIntervalSince(lastInteraction) > 3.5 {
            withAnimation(.easeInOut(duration: 0.2)) { showControls = false }
        }
    }

    private func aspectLabel(_ mode: Int) -> String {
        switch mode {
        case 1: return L("填充")
        case 2: return "16:9"
        case 3: return "4:3"
        default: return L("适应")
        }
    }

    private func speedText(_ value: Double) -> String {
        if value == 1.0 { return "1x" }
        if value == 0.5 { return "0.5x" }
        if value == 0.75 { return "0.75x" }
        if value == 1.25 { return "1.25x" }
        if value == 1.5 { return "1.5x" }
        return "\(String(format: "%.1f", value))x"
    }

    private func fmtTime(_ sec: Double) -> String {
        let s = max(0, Int(sec.isFinite ? sec : 0))
        if s >= 3600 {
            return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        }
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
