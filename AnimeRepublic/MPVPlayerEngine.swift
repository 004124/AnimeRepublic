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
    let engine = Unmanaged<MPVPlayerEngine>.fromOpaque(ctx).takeUnretainedValue()
    engine.readEvents()
}

// MARK: - libmpv 播放引擎（vo=gpu-next + MoltenVK / Metal）

struct VideoTechnicalInfo: Equatable {
    var width: Int = 0
    var height: Int = 0
    var fileSize: Int64 = 0
    var containerFormat: String = ""
    var videoCodec: String = ""
    var pixelFormat: String = ""
    var fps: Double = 0
    var videoBitrate: Int64 = 0
    var audioCodec: String = ""
}

final class MPVPlayerEngine {
    let metalLayer = MPVMetalLayer()
    private var mpv: OpaquePointer?
    private let queue = DispatchQueue(label: "com.anime.mpv", qos: .userInitiated)
    private var isReady = false
    private var pendingLoad: (url: String, headers: [String: String], startTime: Double, speed: Double, audioURL: String?)?
    private var pendingAspectMode = 0
    private var currentDuration: Double = 0
    private var lastTime: Double = 0
    private var eofReported = false
    private var wasPlayingBeforeBackground = false
    private var activeURL: String?
    private var activeAudioURL: String?
    private var pendingAudioURL: String?
    private var activeHeaders: [String: String] = [:]
    private var activeSpeed: Double = 1
    private var lastLayerSize = CGSize.zero
    private var resizeReloadWork: DispatchWorkItem?

    var onTimeUpdate: ((Double, Double) -> Void)?
    var onPlayingChanged: ((Bool) -> Void)?
    var onLoadingChanged: ((Bool) -> Void)?
    var onBuffering: ((Bool) -> Void)?
    var onError: ((String) -> Void)?
    var onEOF: (() -> Void)?
    var onVideoAspect: ((Double) -> Void)?
    var onVideoInfo: ((VideoTechnicalInfo) -> Void)?

    init() {
        metalLayer.contentsScale = UIScreen.main.nativeScale
        metalLayer.framebufferOnly = true
        metalLayer.backgroundColor = UIColor.black.cgColor
        NotificationCenter.default.addObserver(self, selector: #selector(enterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(enterForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        resizeReloadWork?.cancel()
        shutdown()
    }

    // MARK: 挂载 Metal 画面（先有显示层，再初始化 mpv）

    func attachHost(_ host: UIView) {
        metalLayer.contentsScale = UIScreen.main.nativeScale
        if metalLayer.superlayer !== host.layer {
            metalLayer.removeFromSuperlayer()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            metalLayer.frame = host.bounds
            CATransaction.commit()
            host.layer.addSublayer(metalLayer)
        }
        guard !isReady else { return }
        setupMpv()
        isReady = true
        applyAspectMode(pendingAspectMode)
        if let pending = pendingLoad {
            pendingLoad = nil
            loadNow(url: pending.url, headers: pending.headers, startTime: pending.startTime, speed: pending.speed, audioURL: pending.audioURL)
        }
    }

    private func setupMpv() {
        guard let ctx = mpv_create() else { return }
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
        let status = mpv_initialize(ctx)
        if status < 0 {
            let message = String(cString: mpv_error_string(status))
            DispatchQueue.main.async { [weak self] in self?.onError?(message) }
            return
        }
        mpv = ctx
        mpv_observe_property(ctx, 0, "time-pos", MPV_FORMAT_DOUBLE)
        mpv_observe_property(ctx, 0, "duration", MPV_FORMAT_DOUBLE)
        mpv_observe_property(ctx, 0, "pause", MPV_FORMAT_FLAG)
        mpv_observe_property(ctx, 0, "paused-for-cache", MPV_FORMAT_FLAG)
        mpv_observe_property(ctx, 0, "eof-reached", MPV_FORMAT_FLAG)
        mpv_observe_property(ctx, 0, "video-params/aspect", MPV_FORMAT_DOUBLE)
        mpv_set_wakeup_callback(ctx, mpvWakeupCallback, Unmanaged.passUnretained(self).toOpaque())
    }

    private func setFlag(_ name: String, _ value: Bool) {
        guard let ctx = mpv else { return }
        var data: Int32 = value ? 1 : 0
        _ = mpv_set_property(ctx, name, MPV_FORMAT_FLAG, &data)
    }

    private func setDouble(_ name: String, _ value: Double) {
        guard let ctx = mpv else { return }
        var data = value
        _ = mpv_set_property(ctx, name, MPV_FORMAT_DOUBLE, &data)
    }

    private func setString(_ name: String, _ value: String) {
        guard let ctx = mpv else { return }
        _ = mpv_set_property_string(ctx, name, value)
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

    /// 直接读取 mpv 的真实暂停状态，避免 UI 状态与播放器不同步导致点击无效
    var isPaused: Bool? {
        guard let ctx = mpv else { return nil }
        var value: Int32 = 0
        if mpv_get_property(ctx, "pause", MPV_FORMAT_FLAG, &value) >= 0 {
            return value != 0
        }
        return nil
    }

    var isIdleActive: Bool {
        guard let ctx = mpv else { return true }
        var value: Int32 = 0
        if mpv_get_property(ctx, "idle-active", MPV_FORMAT_FLAG, &value) >= 0 {
            return value != 0
        }
        return false
    }

    func load(url: String, headers: [String: String], startTime: Double, speed: Double, audioURL: String? = nil) {
        activeURL = url
        activeAudioURL = audioURL
        activeHeaders = headers
        activeSpeed = speed
        guard isReady, mpv != nil else {
            pendingLoad = (url, headers, startTime, speed, audioURL)
            return
        }
        loadNow(url: url, headers: headers, startTime: startTime, speed: speed, audioURL: audioURL)
    }

    /// 画面承载视图尺寸变化（横竖屏切换、16:9/4:3 比例切换）时调用。
    /// MPVKit 的 MoltenVK 输出不会自动响应 CAMetalLayer 尺寸变化，这里在尺寸稳定后
    /// 以当前播放位置重新加载同一地址，强制重建输出交换链与 gpu-next 视口，避免画面停留在旧方向区域。
    func notifyLayerSize(_ size: CGSize) {
        guard size.width > 10, size.height > 10 else { return }
        let old = lastLayerSize
        lastLayerSize = size
        guard isReady, mpv != nil, activeURL != nil, old.width > 1, old.height > 1 else { return }
        if abs(old.width - size.width) < 1 && abs(old.height - size.height) < 1 { return }
        resizeReloadWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.reloadForLayerSize() }
        resizeReloadWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func reloadForLayerSize() {
        guard isReady, mpv != nil, let url = activeURL else { return }
        let resumeAt = max(0, lastTime)
        var paused = false
        if let ctx = mpv {
            var p: Int32 = 0
            if mpv_get_property(ctx, "pause", MPV_FORMAT_FLAG, &p) >= 0 {
                paused = p != 0
            }
        }
        loadNow(url: url, headers: activeHeaders, startTime: resumeAt, speed: activeSpeed, audioURL: activeAudioURL)
        if paused { setFlag("pause", true) }
    }

    private func loadNow(url: String, headers: [String: String], startTime: Double, speed: Double, audioURL: String? = nil) {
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
        applyAspectMode(pendingAspectMode)
        setFlag("pause", false)
        pendingAudioURL = audioURL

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
        pendingAspectMode = mode
        applyAspectMode(mode)
    }

    private func applyAspectMode(_ mode: Int) {
        setString("options/panscan", mode == 1 ? "1.0" : "0.0")
    }

    func stopPlayback() {
        guard mpv != nil else { return }
        command("stop")
        setString("options/vid", "auto")
    }

    func shutdown() {
        queue.sync {
            guard let ctx = mpv else { return }
            mpv = nil
            isReady = false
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
                    case "video-params/aspect":
                        if prop.format.rawValue == MPV_FORMAT_DOUBLE.rawValue {
                            let aspect = data.assumingMemoryBound(to: Double.self).pointee
                            if aspect.isFinite && aspect > 0 {
                                DispatchQueue.main.async { self.onVideoAspect?(aspect) }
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
                    self.emitVideoInfo()
                    if let audio = self.pendingAudioURL, !audio.isEmpty {
                        self.pendingAudioURL = nil
                        self.queue.async { [weak self] in
                            guard let self else { return }
                            let status = self.command("audio-add", args: [audio, "select", "Bilibili Audio", "und"])
                            if status < 0 {
                                let message = String(cString: mpv_error_string(status))
                                DispatchQueue.main.async { self.onError?(message) }
                            }
                        }
                        self.queue.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                            self?.emitVideoInfo()
                        }
                    }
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

    // MARK: 视频技术信息

    private func getInt64Property(_ name: String) -> Int64 {
        guard let ctx = mpv else { return 0 }
        var value: Int64 = 0
        if mpv_get_property(ctx, name, MPV_FORMAT_INT64, &value) >= 0 { return value }
        return 0
    }

    private func getDoubleProperty(_ name: String) -> Double {
        guard let ctx = mpv else { return 0 }
        var value: Double = 0
        if mpv_get_property(ctx, name, MPV_FORMAT_DOUBLE, &value) >= 0 { return value }
        return 0
    }

    private func getStringProperty(_ name: String) -> String {
        guard let ctx = mpv else { return "" }
        var ptr: UnsafeMutablePointer<CChar>?
        if mpv_get_property(ctx, name, MPV_FORMAT_STRING, &ptr) >= 0, let p = ptr {
            let value = String(cString: p)
            mpv_free(UnsafeMutableRawPointer(p))
            return value
        }
        return ""
    }

    private func readVideoInfo() -> VideoTechnicalInfo {
        var info = VideoTechnicalInfo()
        info.width = Int(getInt64Property("video-params/w"))
        info.height = Int(getInt64Property("video-params/h"))
        info.fileSize = getInt64Property("file-size")
        info.containerFormat = getStringProperty("file-format")
        info.videoCodec = getStringProperty("video-codec")
        info.pixelFormat = getStringProperty("video-format")
        info.fps = getDoubleProperty("container-fps")
        info.videoBitrate = getInt64Property("video-bitrate")
        info.audioCodec = getStringProperty("audio-codec")
        return info
    }

    private func emitVideoInfo() {
        let info = readVideoInfo()
        DispatchQueue.main.async { [weak self] in self?.onVideoInfo?(info) }
    }
}

// MARK: - SwiftUI 视频画面承载

final class MPVPlayerViewController: UIViewController {
    var engine: MPVPlayerEngine?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.clipsToBounds = true
        if let engine {
            engine.attachHost(view)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let engine else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        engine.metalLayer.frame = view.bounds
        engine.metalLayer.contentsScale = UIScreen.main.nativeScale
        CATransaction.commit()
        engine.notifyLayerSize(view.bounds.size)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.view.setNeedsLayout()
            self?.view.layoutIfNeeded()
        }, completion: { [weak self] _ in
            self?.view.setNeedsLayout()
            self?.view.layoutIfNeeded()
        })
    }
}

struct MPVVideoSurface: UIViewControllerRepresentable {
    let engine: MPVPlayerEngine
    var aspectMode: Int = 0

    func makeUIViewController(context: Context) -> MPVPlayerViewController {
        let vc = MPVPlayerViewController()
        vc.engine = engine
        engine.setAspectMode(aspectMode)
        return vc
    }

    func updateUIViewController(_ uiViewController: MPVPlayerViewController, context: Context) {
        uiViewController.engine = engine
        engine.setAspectMode(aspectMode)
        uiViewController.view.setNeedsLayout()
    }
}
