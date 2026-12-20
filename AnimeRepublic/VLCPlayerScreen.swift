import SwiftUI
import UIKit
import MobileVLCKit

struct VLCPlaybackRequest: Identifiable, Equatable {
    let id = UUID()
    let url: String
    let title: String
    let headers: [String: String]
}

final class VLCPlayerController: ObservableObject {
    let player = VLCMediaPlayer()
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var errorText: String?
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
        player.drawable = view
        if !started {
            started = true
            player.play()
            isPlaying = true
        }
    }

    func togglePlay() {
        if player.isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }
    }

    func seek(to seconds: Double) {
        let total = Double(player.media?.length.intValue ?? 0) / 1000.0
        guard total > 0 else { return }
        let pos = max(0, min(1, seconds / total))
        player.position = Float(pos)
        currentTime = seconds
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player.stop()
        isPlaying = false
    }

    private func tick() {
        isPlaying = player.isPlaying
        let t = Double(player.time.intValue) / 1000.0
        if t >= 0 && t.isFinite { currentTime = t }
        let d = Double(player.media?.length.intValue ?? 0) / 1000.0
        if d > 0 && d.isFinite { duration = d }
    }
}

struct VLCVideoContainer: UIViewRepresentable {
    let controller: VLCPlayerController

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        controller.attach(view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct VLCPlayerScreen: View {
    let request: VLCPlaybackRequest
    var onProgress: (Double, Double) -> Void
    var onClose: () -> Void

    @StateObject private var controller: VLCPlayerController
    @State private var showControls = true
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0

    init(request: VLCPlaybackRequest,
         onProgress: @escaping (Double, Double) -> Void,
         onClose: @escaping () -> Void) {
        self.request = request
        self.onProgress = onProgress
        self.onClose = onClose
        let url = URL(string: request.url) ?? URL(string: "about:blank")!
        _controller = StateObject(wrappedValue: VLCPlayerController(url: url, headers: request.headers))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VLCVideoContainer(controller: controller)
                .ignoresSafeArea()
                .onTapGesture { showControls.toggle() }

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

            if showControls {
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        Button {
                            controller.stop()
                            onClose()
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(Color.white.opacity(0.16), in: Circle())
                        }
                        .buttonStyle(.plain)
                        Text(request.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer()
                        Text("VLC 解码")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.14), in: Capsule())
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    Spacer()

                    VStack(spacing: 10) {
                        Slider(value: Binding(get: { scrubbing ? scrubValue : controller.currentTime },
                                              set: { scrubValue = $0 }),
                               in: 0...max(controller.duration, 1),
                               onEditingChanged: { editing in
                                   if editing {
                                       scrubbing = true
                                       scrubValue = controller.currentTime
                                   } else {
                                       scrubbing = false
                                       controller.seek(to: scrubValue)
                                   }
                               })
                            .tint(.white)
                        HStack {
                            Text(fmtTime(scrubbing ? scrubValue : controller.currentTime))
                            Spacer()
                            Text(fmtTime(controller.duration))
                        }
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.72))

                        Button {
                            controller.togglePlay()
                        } label: {
                            Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 54, height: 54)
                                .background(Color.white.opacity(0.18), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                    .padding(.top, 14)
                    .background(
                        LinearGradient(colors: [Color.clear, Color.black.opacity(0.72)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                }
                .background(
                    LinearGradient(colors: [Color.black.opacity(0.65), Color.clear],
                                   startPoint: .top, endPoint: .bottom)
                )
            }
        }
        .onChange(of: controller.currentTime) { t in
            onProgress(t, controller.duration)
        }
    }

    private func fmtTime(_ sec: Double) -> String {
        let s = max(0, Int(sec))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
