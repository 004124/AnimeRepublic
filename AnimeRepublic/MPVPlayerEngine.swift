import Foundation
import SwiftUI
import UIKit
import QuartzCore
import Libmpv

// MARK: - Metal 渲染层（MPVKit 官方 demo 适配）

final class MPVMetalLayer: CAMetalLayer {
    override var drawableSize: CGSize {
        get { super.drawableSize }
        set {
            if Int(newValue.width) > 1 && Int(newValue.height) > 1 {
                super.drawableSize = newValue
            }
        }
    }

    override var wantsExtendedDynamicRangeContent: Bool {
        get { super.wantsExtendedDynamicRangeContent }
        set {
            if Thread.isMainThread {
                super.wantsExtendedDynamicRangeContent = newValue
            } else {
                DispatchQueue.main.sync {
                    super.wantsExtendedDynamicRangeContent = newValue
                }
            }
        }
    }
}

private let mpvWakeupCallback: @convention(c) (UnsafeMutableRawPointer?) -> Void = { ctx in
    guard let ctx else { return }
    let controller = Unmanaged<MPVPlayerController>.fromOpaque(ctx).takeUnretainedValue()
    controller.readEvents()
}

// MARK: - libmpv 控制器（vo=gpu-next + MoltenVK/Metal）

final class MPVPlayerController {
    let metalLayer = MPVMetalLayer()
    private var mpv: OpaquePointer?
    private let queue = DispatchQueue(label: "com.anime.mpv", qos: .userInitiated)
    private var currentDuration: Double = 0
    private var lastTime: Double = 0
    private var eofReported = false
    private var wasPlayingBeforeBackground = false

    var onTimeUpdate: ((Double, Double) -> Void)?
    var onPlayingChanged: ((Bool) -> Void)?
    var onLoadingChanged: ((Bool) -> Void)?
    var onBuffering: ((Bool) -> Void)?
    var onError: ((String) -> Void)?
    var onEOF: (() -> Void)?

    init() {
        metalLayer.contentsScale = UIScreen.main.nativeScale
        metalLayer.framebufferOnly = true
        metalLayer.backgroundColor = UIColor.black.cgColor
        setupMpv()
        NotificationCenter.default.addObserver(self, selector: #selector(enterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(enterForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        shutdown()
    }

    private func setupMpv() {
        guard let ctx = mpv_create() else { return }
        mpv = ctx
        mpv_request_log_messages(ctx, "no")
        mpv_set_option_string(ctx, "vo", "gpu-next")
        mpv_set_option_string(ctx, "gpu-api", "vulkan")
        mpv_set_option_string(ctx, "gpu-context", "moltenvk")
        mpv_set_option_string(ctx, "hwdec", "videotoolbox")
        mpv_set_option_string(ctx, "video-rotate", "no")
        mpv_set_option_string(ctx, "subs-match-os-language", "yes")
        mpv_set_option_string(ctx, "subs-fallback", "yes")
        mpv_set_option_string(ctx, "keep-open", "no")
        mpv_set_option_string(ctx, "idle", "yes")
        mpv_set_option_string(ctx, "input-default-bindings", "no")
        mpv_set_option_string(ctx, "input-vo-keyboard", "no")
        mpv_set_option_string(ctx, "osc", "no")
        mpv_set_option_string(ctx, "osd-level", "0")
        mpv_set_option_string(ctx, "hr-seek", "yes")
        mpv_set_option_string(ctx, "cache", "yes")
        mpv_set_option_string(ctx, "demuxer-max-bytes", "150MiB")
        mpv_set_option_string(ctx, "demuxer-max-back-bytes", "50MiB")
        mpv_set_option_string(ctx, "user-agent", AnimeAPI.ua)
        mpv_set_option_string(ctx, "referrer", "")
        var wid = Int64(Int(bitPattern: Unmanaged.passUnretained(metalLayer).toOpaque()))
        mpv_set_option(ctx, "wid", MPV_FORMAT_INT64, &wid)
        checkError(mpv_initialize(ctx))

        mpv_observe_property(ctx, 0, "time-pos", MPV_FORMAT_DOUBLE)
        mpv_observe_property(ctx, 0, "duration", MPV_FORMAT_DOUBLE)
        mpv_observe_property(ctx, 0, "pause", MPV_FORMAT_FLAG)
        mpv_observe_property(ctx, 0, "paused-for-cache", MPV_FORMAT_FLAG)
        mpv_observe_property(ctx, 0, "eof-reached", MPV_FORMAT_FLAG)
        mpv_set_wakeup_callback(ctx, mpvWakeupCallback, Unmanaged.passUnretained(self).toOpaque())
    }

    private func checkError(_ status: Int32) {
        if status < 0 {
            KSLogError(String(cString: mpv_error_string(status)))
        }
    }

    private func KSLogError(_ message: String) {
        NSLog("[MPV] %@", message)
    }

    // MARK: 属性 / 命令

    private func setFlag(_ name: String, _ value: Bool) {
        guard let ctx = mpv else { return }
        var data: Int32 = value ? 1 : 0
        checkError(mpv_set_property(ctx, name, MPV_FORMAT_FLAG, &data))
    }

    private func setDouble(_ name: String, _ value: Double) {
        guard let ctx = mpv else { return }
        var data = value
        checkError(mpv_set_property(ctx, name, MPV_FORMAT_DOUBLE, &data))
    }

    private func setString(_ name: String, _ value: String) {
        guard let ctx = mpv else { return }
        checkError(mpv_set_property_string(ctx, name, value))
    }

    @discardableResult
    private func command(_ command: String, args: [String?] = []) -> Int32 {
        guard let ctx = mpv else { return -1 }
        var strArgs: [String?] = args
        strArgs.insert(command, at: 0)
        strArgs.append(nil)
        var cargs = strArgs.map { $0.flatMap { UnsafePointer<CChar>(strdup($0)) } }
        defer {
            for ptr in cargs where ptr != nil {
                free(UnsafeMutablePointer(mutating: ptr!))
            }
        }
        return mpv_command(ctx, &cargs)
    }

    // MARK: 对外控制

    func load(url: String, headers: [String: String], startTime: Double, speed: Double) {
        guard let ctx = mpv else { return }
        eofReported = false
        currentDuration = 0
        lastTime = 0

        let ua = headers["User-Agent"] ?? AnimeAPI.ua
        setString("options/user-agent", ua)
        if let referrer = headers["Referer"], !referrer.isEmpty {
            setString("options/referrer", referrer)
        } else {
            setString("options/referrer", "")
        }
        let others = headers.filter { $0.key != "User-Agent" && $0.key.lowercased() != "referer" }
        if others.isEmpty {
            setString("options/http-header-fields", "")
        } else {
            let fields = others.map { "\($0.key): \($0.value)" }.joined(separator: ",")
            setString("options/http-header-fields", fields)
        }
        setDouble("speed", speed)
        setFlag("pause", false)

        var args: [String?] = [url, "replace", "-1"]
        if startTime > 1.5 {
            args.append("start=\(String(format: "%.3f", startTime))")
        }
        let status = command("loadfile", args: args)
        if status < 0 {
            let message = String(cString: mpv_error_string(status))
            DispatchQueue.main.async { [weak self] in self?.onError?(message) }
        }
        _ = ctx
    }

    func play() {
        setFlag("pause", false)
    }

    func pause() {
        setFlag("pause", true)
    }

    func togglePause() {
        guard let ctx = mpv else { return }
        var value: Int32 = 0
        if mpv_get_property(ctx, "pause", MPV_FORMAT_FLAG, &value) >= 0 {
            setFlag("pause", value == 0)
        }
    }

    func seek(to seconds: Double) {
        let target = max(0, seconds)
        command("seek", args: [String(format: "%.3f", target), "absolute+exact"])
    }

    func setSpeed(_ speed: Double) {
        setDouble("speed", speed)
    }

    func setAspectMode(_ mode: Int) {
        setString("options/panscan", mode == 1 ? "1.0" : "0.0")
    }

    func stopPlayback() {
        command("stop")
        setString("options/vid", "auto")
    }

    func shutdown() {
        queue.sync {
            guard let ctx = mpv else { return }
            mpv = nil
            mpv_set_wakeup_callback(ctx, nil, nil)
            mpv_terminate_destroy(ctx)
        }
    }

    @objc private func enterBackground() {
        wasPlayingBeforeBackground = false
        guard let ctx = mpv else { return }
        var paused: Int32 = 0
        if mpv_get_property(ctx, "pause", MPV_FORMAT_FLAG, &paused) >= 0 {
            wasPlayingBeforeBackground = paused == 0
        }
        pause()
        setString("options/vid", "no")
    }

    @objc private func enterForeground() {
        setString("options/vid", "auto")
        if wasPlayingBeforeBackground {
            play()
        }
    }

    // MARK: 事件循环

    func readEvents() {
        queue.async { [weak self] in
            guard let self, let ctx = self.mpv else { return }
            eventLoop: while self.mpv != nil {
                guard let event = mpv_wait_event(ctx, 0) else { break }
                let eid = event.pointee.event_id
                switch eid {
                case MPV_EVENT_NONE:
                    break eventLoop
                case MPV_EVENT_PROPERTY_CHANGE:
                    guard let raw = event.pointee.data else { break }
                    let prop = raw.assumingMemoryBound(to: mpv_event_property.self).pointee
                    guard let namePtr = prop.name, let data = prop.data else { break }
                    let name = String(cString: namePtr)
                    switch name {
                    case "time-pos":
                        if prop.format.rawValue == MPV_FORMAT_DOUBLE.rawValue {
                            let value = data.assumingMemoryBound(to: Double.self).pointee
                            self.lastTime = value
                            let total = self.currentDuration
                            DispatchQueue.main.async { self.onTimeUpdate?(value, total) }
                        }
                    case "duration":
                        if prop.format.rawValue == MPV_FORMAT_DOUBLE.rawValue {
                            let value = data.assumingMemoryBound(to: Double.self).pointee
                            if value.isFinite && value > 0 {
                                self.currentDuration = value
                                let time = self.lastTime
                                DispatchQueue.main.async { self.onTimeUpdate?(time, value) }
                            }
                        }
                    case "pause":
                        if prop.format.rawValue == MPV_FORMAT_FLAG.rawValue {
                            let paused = data.assumingMemoryBound(to: Int32.self).pointee != 0
                            DispatchQueue.main.async { self.onPlayingChanged?(!paused) }
                        }
                    case "paused-for-cache":
                        if prop.format.rawValue == MPV_FORMAT_FLAG.rawValue {
                            let buffering = data.assumingMemoryBound(to: Int32.self).pointee != 0
                            DispatchQueue.main.async { self.onBuffering?(buffering) }
                        }
                    case "eof-reached":
                        if prop.format.rawValue == MPV_FORMAT_FLAG.rawValue {
                            let eof = data.assumingMemoryBound(to: Int32.self).pointee != 0
                            if eof && !self.eofReported {
                                self.eofReported = true
                                DispatchQueue.main.async { self.onEOF?() }
                            } else if !eof {
                                self.eofReported = false
                            }
                        }
                    default:
                        break
                    }
                case MPV_EVENT_START_FILE:
                    self.eofReported = false
                    self.currentDuration = 0
                    self.lastTime = 0
                    DispatchQueue.main.async { self.onLoadingChanged?(true) }
                case MPV_EVENT_FILE_LOADED:
                    DispatchQueue.main.async { self.onLoadingChanged?(false) }
                case MPV_EVENT_END_FILE:
                    if let raw = event.pointee.data {
                        let end = raw.assumingMemoryBound(to: mpv_event_end_file.self).pointee
                        if end.reason.rawValue == MPV_END_FILE_REASON_ERROR.rawValue {
                            let message = end.error < 0 ? String(cString: mpv_error_string(end.error)) : "播放失败"
                            DispatchQueue.main.async { self.onError?(message) }
                        }
                    }
                case MPV_EVENT_SHUTDOWN:
                    break eventLoop
                default:
                    break
                }
            }
        }
    }
}

// MARK: - SwiftUI 视频画面承载

final class MPVSurfaceContainer: UIView {
    weak var controller: MPVPlayerController?

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let layer = controller?.metalLayer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = bounds
        layer.contentsScale = UIScreen.main.nativeScale
        CATransaction.commit()
    }
}

struct MPVVideoSurface: UIViewRepresentable {
    let controller: MPVPlayerController
    var aspectMode: Int = 0

    func makeUIView(context: Context) -> MPVSurfaceContainer {
        let host = MPVSurfaceContainer()
        host.backgroundColor = .black
        host.controller = controller
        controller.metalLayer.frame = host.bounds
        controller.metalLayer.contentsScale = UIScreen.main.nativeScale
        host.layer.addSublayer(controller.metalLayer)
        controller.setAspectMode(aspectMode)
        return host
    }

    func updateUIView(_ uiView: MPVSurfaceContainer, context: Context) {
        uiView.controller = controller
        controller.metalLayer.frame = uiView.bounds
        controller.setAspectMode(aspectMode)
    }
}
