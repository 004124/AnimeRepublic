import SwiftUI
import AVFoundation
import AVKit
import MediaPlayer
import UIKit

struct MusicPlayRequest: Identifiable {
    let id = UUID()
    let animeId: String
    let name: String
    let pic: String
    let source: AnimeSource
    let startIndex: Int
    var resumePosition: Double = 0
    var siteSubID: String = ""
    var siteKey: String = ""
    var siteName: String = ""
    var trackPics: [String] = []
    var trackArtistIds: [String] = []
    var trackArtistNames: [String] = []
}

enum MusicRepeatMode {
    case off
    case all
    case one

    var icon: String {
        switch self {
        case .one: return "repeat.1"
        default: return "repeat"
        }
    }
}

final class MusicPlayerViewModel: ObservableObject {
    static let shared = MusicPlayerViewModel()

    let player = AVPlayer()
    @Published private(set) var request: MusicPlayRequest
    @Published var hasSession = false

    @Published var isPlaying = false
    @Published var isLoading = true
    @Published var errorText: String?
    @Published var currentIndex: Int
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var shuffle = false
    @Published var repeatMode: MusicRepeatMode = .all
    @Published var lyrics: [MusicLyricLine] = []
    @Published var currentLyricIndex: Int?
    @Published var artworkImage: UIImage?

    var onSaveProgress: ((Double, Double, Int, Bool) -> Void)?

    private var lastSaveAt = Date.distantPast
    private var didApplyResume = false
    private var lyricLoadToken = 0
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusObserver: NSKeyValueObservation?
    private var loadToken = 0
    private var stopped = false
    private var artwork: MPMediaItemArtwork?
    private var remoteTokens: [Any] = []

    private init() {
        let emptySource = AnimeSource(id: "", name: "", play: "", quality: "", episodes: [], directURLs: [])
        self.request = MusicPlayRequest(animeId: "", name: "", pic: "", source: emptySource, startIndex: 0)
        self.currentIndex = 0
        prepareAudioSession()
        addTimeObserver()
        setupRemoteCommands()
    }

    func start(_ req: MusicPlayRequest) {
        request = req
        hasSession = true
        currentIndex = req.startIndex
        isPlaying = false
        isLoading = true
        errorText = nil
        currentTime = 0
        duration = 0
        lyrics = []
        currentLyricIndex = nil
        stopped = false
        didApplyResume = false
        lastSaveAt = Date.distantPast
        artwork = nil
        artworkImage = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        load(index: currentIndex)
    }

    func startIfNeeded(_ req: MusicPlayRequest) {
        if hasSession && request.id == req.id { return }
        start(req)
    }

    deinit {
        stop()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        statusObserver?.invalidate()
        for token in remoteTokens {
            MPRemoteCommandCenter.shared().playCommand.removeTarget(token)
            MPRemoteCommandCenter.shared().pauseCommand.removeTarget(token)
            MPRemoteCommandCenter.shared().nextTrackCommand.removeTarget(token)
            MPRemoteCommandCenter.shared().previousTrackCommand.removeTarget(token)
            MPRemoteCommandCenter.shared().changePlaybackPositionCommand.removeTarget(token)
        }
    }

    var tracks: [String] { request.source.episodes }

    var currentRawURL: String {
        guard request.source.directURLs.indices.contains(currentIndex) else { return "" }
        return request.source.directURLs[currentIndex]
    }

    var trackTitle: String {
        let full = tracks.indices.contains(currentIndex) ? tracks[currentIndex] : request.name
        if let range = full.range(of: " - ") {
            return String(full[..<range.lowerBound])
        }
        return full
    }

    var trackAlbum: String {
        let full = tracks.indices.contains(currentIndex) ? tracks[currentIndex] : ""
        if let range = full.range(of: " - ") {
            return String(full[range.upperBound...])
        }
        return request.source.name
    }

    var currentLyricText: String {
        if let idx = currentLyricIndex, lyrics.indices.contains(idx) {
            return lyrics[idx].text
        }
        return lyrics.first?.text ?? ""
    }

    private func prepareAudioSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func addTimeObserver() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            let sec = CMTimeGetSeconds(time)
            if sec.isFinite && sec >= 0 { self.currentTime = sec }
            if let d = self.player.currentItem?.duration {
                let total = CMTimeGetSeconds(d)
                if total.isFinite && total > 0 { self.duration = total }
            }
            self.updateLyricIndex(for: self.currentTime)
            self.updateNowPlayingInfo()
            if self.isPlaying && Date().timeIntervalSince(self.lastSaveAt) >= 5 {
                self.lastSaveAt = Date()
                self.saveProgress(completed: false)
            }
        }
    }

    private func saveProgress(completed: Bool) {
        onSaveProgress?(currentTime, duration, currentIndex, completed)
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true

        remoteTokens.append(center.playCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.play() }
            return .success
        })
        remoteTokens.append(center.pauseCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.pause() }
            return .success
        })
        remoteTokens.append(center.nextTrackCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.next(auto: false) }
            return .success
        })
        remoteTokens.append(center.previousTrackCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.previous() }
            return .success
        })
        let posToken = center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            DispatchQueue.main.async { self?.seek(to: e.positionTime) }
            return .success
        }
        remoteTokens.append(posToken)
    }

    func start() {
        load(index: currentIndex)
    }

    func stop() {
        if !stopped && hasSession { saveProgress(completed: false) }
        stopped = true
        hasSession = false
        loadToken += 1
        player.pause()
        player.replaceCurrentItem(with: nil)
        isPlaying = false
        isLoading = false
        artwork = nil
        artworkImage = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func load(index: Int) {
        guard tracks.indices.contains(index) else { return }
        stopped = false
        loadToken += 1
        let token = loadToken
        currentIndex = index
        isLoading = true
        errorText = nil
        currentTime = 0
        duration = 0
        isPlaying = false
        player.pause()
        player.replaceCurrentItem(with: nil)
        loadArtwork()

        let raw = request.source.directURLs.indices.contains(index) ? request.source.directURLs[index] : ""
        lyrics = []
        currentLyricIndex = nil
        lyricLoadToken += 1
        let myLyricToken = lyricLoadToken
        if raw.hasPrefix("kuwo:") {
            let songId = String(raw.dropFirst(5))
            Task {
                let loaded = await BuiltinHanxiaoquan.lyrics(songId: songId)
                await MainActor.run {
                    guard myLyricToken == self.lyricLoadToken else { return }
                    self.lyrics = loaded
                    self.updateLyricIndex(for: self.currentTime)
                }
            }
        } else if raw.hasPrefix("netease:") {
            let songId = String(raw.dropFirst(8))
            Task {
                let loaded = (try? await NeteaseSession.shared.lyrics(songId: songId)) ?? []
                await MainActor.run {
                    guard myLyricToken == self.lyricLoadToken else { return }
                    self.lyrics = loaded
                    self.updateLyricIndex(for: self.currentTime)
                }
            }
        }
        Task {
            do {
                let urlString: String
                if raw.hasPrefix("kuwo:") {
                    urlString = try await BuiltinHanxiaoquan.playURL(songId: String(raw.dropFirst(5)))
                } else if raw.hasPrefix("netease:") {
                    urlString = try await NeteaseSession.shared.songURL(songId: String(raw.dropFirst(8)))
                } else if raw.hasPrefix("http") {
                    urlString = raw
                } else if !request.source.drpyExt.isEmpty {
                    // 酷狗等 drpy2 音乐源通过规则 play 解析真实播放地址
                    urlString = try await DrpyEngine.shared.playURL(ext: request.source.drpyExt,
                                                                    flag: request.source.play,
                                                                    id: raw)
                } else {
                    throw AnimeError.message("音乐播放地址无效")
                }
                guard let url = URL(string: urlString) else {
                    throw AnimeError.message("音乐播放地址无效")
                }
                let options = AnimePlayerViewModel.assetOptions(for: url)
                await MainActor.run {
                    guard token == self.loadToken, !self.stopped else { return }
                    let asset = AVURLAsset(url: url, options: options)
                    let item = AVPlayerItem(asset: asset)
                    self.observe(item: item)
                    self.player.replaceCurrentItem(with: item)
                    self.isLoading = false
                    self.play()
                    if !self.didApplyResume, index == self.request.startIndex, self.request.resumePosition > 1.5 {
                        self.didApplyResume = true
                        self.seek(to: self.request.resumePosition)
                    }
                    self.updateNowPlayingInfo()
                    self.saveProgress(completed: false)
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

    private func observe(item: AVPlayerItem) {
        statusObserver?.invalidate()
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if item.status == .failed {
                    self.isLoading = false
                    self.isPlaying = false
                    self.errorText = item.error?.localizedDescription ?? "音乐加载失败"
                } else if item.status == .readyToPlay {
                    let total = CMTimeGetSeconds(item.duration)
                    if total.isFinite && total > 0 {
                        self.duration = total
                        self.updateNowPlayingInfo()
                    }
                }
            }
        }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
                                                             object: item,
                                                             queue: .main) { [weak self] _ in
            self?.handleTrackEnd()
        }
    }

    func play() {
        prepareAudioSession()
        if duration > 0 && currentTime >= duration - 0.5 {
            seek(to: 0)
        }
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func pause() {
        player.pause()
        isPlaying = false
        saveProgress(completed: false)
        updateNowPlayingInfo()
    }

    /// 开始播放影片/视频时自动暂停音乐，避免后台继续播放
    func pauseForVideo() {
        guard hasSession else { return }
        if isPlaying || player.timeControlStatus == .playing {
            player.pause()
            isPlaying = false
            updateNowPlayingInfo()
        }
    }

    func togglePlay() {
        if isPlaying { pause() } else { play() }
    }

    func retry() {
        load(index: currentIndex)
    }

    func seek(to value: Double) {
        let clamped = min(max(value, 0), max(duration, 0))
        currentTime = clamped
        updateLyricIndex(for: clamped)
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600)) { _ in
            DispatchQueue.main.async {
                self.currentTime = clamped
                self.updateLyricIndex(for: clamped)
                self.updateNowPlayingInfo()
            }
        }
    }

    private func updateLyricIndex(for time: Double) {
        guard !lyrics.isEmpty else {
            if currentLyricIndex != nil { currentLyricIndex = nil }
            return
        }
        var idx: Int?
        for (i, line) in lyrics.enumerated() {
            if line.time <= time + 0.12 {
                idx = i
            } else {
                break
            }
        }
        if idx != currentLyricIndex {
            currentLyricIndex = idx
        }
    }

    func playTrack(at index: Int) {
        guard tracks.indices.contains(index) else { return }
        saveProgress(completed: false)
        load(index: index)
    }

    func next(auto: Bool = false) {
        let count = tracks.count
        guard count > 0 else { return }
        if auto && !PlayerPrefs.autoNext {
            saveProgress(completed: true)
            isPlaying = false
            updateNowPlayingInfo()
            return
        }
        if auto {
            if repeatMode == .one {
                saveProgress(completed: true)
                seek(to: 0)
                play()
                return
            }
            if repeatMode == .off && currentIndex == count - 1 {
                saveProgress(completed: true)
                isPlaying = false
                updateNowPlayingInfo()
                return
            }
        }
        guard count > 1 else {
            if auto { saveProgress(completed: true); isPlaying = false }
            return
        }
        saveProgress(completed: false)
        var nextIndex = currentIndex
        if shuffle {
            while nextIndex == currentIndex {
                nextIndex = Int.random(in: 0..<count)
            }
        } else {
            nextIndex = (currentIndex + 1) % count
        }
        load(index: nextIndex)
    }

    func previous() {
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        let count = tracks.count
        guard count > 1 else {
            seek(to: 0)
            return
        }
        saveProgress(completed: false)
        var prev = currentIndex
        if shuffle {
            while prev == currentIndex { prev = Int.random(in: 0..<count) }
        } else {
            prev = (currentIndex - 1 + count) % count
        }
        load(index: prev)
    }

    private func handleTrackEnd() {
        next(auto: true)
    }

    func toggleShuffle() {
        shuffle.toggle()
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    private func loadArtwork() {
        let pic = currentPic
        artworkImage = nil
        artwork = nil
        guard !pic.isEmpty else {
            updateNowPlayingInfo()
            return
        }
        let token = loadToken
        Task {
            guard let image = await AnimeImageLoader.shared.load(pic, maxPixel: 900) else { return }
            let art = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            await MainActor.run {
                guard token == self.loadToken else { return }
                self.artwork = art
                self.artworkImage = image
                self.updateNowPlayingInfo()
            }
        }
    }

    var currentPic: String {
        if request.trackPics.indices.contains(currentIndex), !request.trackPics[currentIndex].isEmpty {
            return request.trackPics[currentIndex]
        }
        return request.pic
    }

    private func updateNowPlayingInfo() {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: trackTitle,
            MPMediaItemPropertyArtist: request.name,
            MPMediaItemPropertyAlbumTitle: trackAlbum,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPMediaItemPropertyPlaybackDuration: duration
        ]
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

// MARK: - Apple Music 风格音乐播放器

struct MusicPlayerView: View {
    let request: MusicPlayRequest
    var onClose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutDirection) private var layoutDirection
    @EnvironmentObject private var library: AnimeLibrary
    @ObservedObject private var vm = MusicPlayerViewModel.shared
    @ObservedObject private var favorites = MusicFavoritesStore.shared
    @State private var showQueue = false
    @State private var showLyrics = false
    @State private var scrubValue: Double?
    @State private var commentTarget: NeteaseSong?
    @State private var selectedArtist: NeteaseArtist?

    init(request: MusicPlayRequest, onClose: @escaping () -> Void) {
        self.request = request
        self.onClose = onClose
    }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                topBar
                if showLyrics {
                    lyricsPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 24)
                        .padding(.top, 4)
                } else {
                    Spacer(minLength: 8)
                    artworkView
                        .padding(.horizontal, 30)
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.25)) { showLyrics = true }
                        }
                    Spacer(minLength: 12)
                    trackInfo
                        .padding(.horizontal, 28)
                    if !vm.currentLyricText.isEmpty {
                        Text(vm.currentLyricText)
                            .font(AnimeFont.fixed(size: 14))
                            .foregroundStyle(.white.opacity(0.72))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 32)
                            .padding(.top, 10)
                            .animation(.easeInOut(duration: 0.22), value: vm.currentLyricText)
                    }
                }
                progressSection
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 28)
                    .padding(.top, 16)
                controlsRow
                    .padding(.top, 10)
                bottomBar
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 30)
                    .padding(.top, 14)
                    .padding(.bottom, 14)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.layoutDirection, .leftToRight)
        .preferredColorScheme(.dark)
        .environment(\.font, AnimeFont.fixed(size: 15))
        .onAppear {
            vm.onSaveProgress = { position, duration, index, completed in
                let rawNow = vm.currentRawURL
                let isNetease = rawNow.hasPrefix("netease:")
                let songId = isNetease ? String(rawNow.dropFirst(8)) : ""
                let fullTitle = vm.tracks.indices.contains(index) ? vm.tracks[index] : request.name
                var trackTitle = fullTitle
                if isNetease, let range = fullTitle.range(of: " - ") {
                    trackTitle = String(fullTitle[..<range.lowerBound])
                }
                let recordId = isNetease ? "netease-\(songId)" : request.animeId
                let recordPic = isNetease ? vm.currentPic : request.pic
                library.upsertHistory(WatchRecord(animeId: recordId,
                                                  name: isNetease ? trackTitle : request.name,
                                                  pic: recordPic,
                                                  sourceName: request.source.name,
                                                  play: isNetease ? "netease" : request.source.play,
                                                  quality: isNetease ? "" : request.source.quality,
                                                  episode: isNetease ? 0 : index,
                                                  position: completed ? max(duration, position) : position,
                                                  duration: duration,
                                                  updatedAt: Date().timeIntervalSince1970,
                                                  siteSubID: isNetease ? nil : (request.siteSubID.isEmpty ? nil : request.siteSubID),
                                                  siteKey: isNetease ? "netease" : (request.siteKey.isEmpty ? nil : request.siteKey),
                                                  siteName: isNetease ? L("网易云音乐") : (request.siteName.isEmpty ? nil : request.siteName)))
            }
            vm.startIfNeeded(request)
        }
        .sheet(isPresented: $showQueue) {
            queueSheet
        }
        .sheet(item: $commentTarget) { song in
            NeteaseCommentsSheet(song: song)
        }
        .fullScreenCover(item: $selectedArtist) { artist in
            NeteaseArtistDetailView(artist: artist)
                .environmentObject(library)
        }
    }

    private var currentNeteaseSong: NeteaseSong? {
        let raw = vm.currentRawURL
        guard raw.hasPrefix("netease:") else { return nil }
        let id = String(raw.dropFirst(8))
        let full = vm.tracks.indices.contains(vm.currentIndex) ? vm.tracks[vm.currentIndex] : request.name
        var title = full
        var artist = ""
        if let range = full.range(of: " - ") {
            title = String(full[..<range.lowerBound])
            artist = String(full[range.upperBound...])
        }
        return NeteaseSong(id: id,
                           name: title,
                           artist: artist,
                           album: vm.trackAlbum,
                           pic: vm.currentPic,
                           duration: Int(vm.duration * 1000),
                           fee: 0)
    }

    private var currentTrackArtistName: String {
        if request.trackArtistNames.indices.contains(vm.currentIndex) {
            let name = request.trackArtistNames[vm.currentIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty { return name }
        }
        let full = vm.tracks.indices.contains(vm.currentIndex) ? vm.tracks[vm.currentIndex] : request.name
        if let range = full.range(of: " - ") {
            return String(full[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    private var currentTrackArtistId: String {
        if request.trackArtistIds.indices.contains(vm.currentIndex) {
            return request.trackArtistIds[vm.currentIndex]
        }
        return ""
    }

    private func openCurrentArtist() {
        let name = currentTrackArtistName
        guard !name.isEmpty else { return }
        selectedArtist = NeteaseArtist(id: currentTrackArtistId,
                                      name: name,
                                      pic: vm.currentPic.isEmpty ? request.pic : vm.currentPic)
    }

    private var background: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let artwork = vm.artworkImage {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .saturation(1.35)
                        .blur(radius: 55)
                        .scaleEffect(1.18)
                        .opacity(0.88)
                } else {
                    LinearGradient(colors: [Color(red: 0.20, green: 0.14, blue: 0.34), Color.black],
                                   startPoint: .top, endPoint: .bottom)
                }
                LinearGradient(colors: [Color.black.opacity(0.18), Color.black.opacity(0.30), Color.black.opacity(0.72)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack {
            Button {
                onClose()
                dismiss()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(AnimeFont.fixed(size: 16))
                    Text("返回")
                        .font(AnimeFont.fixed(size: 14))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .frame(height: 38)
                .background(Color.white.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
            VStack(spacing: 2) {
                Text("正在播放")
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(.white.opacity(0.62))
                Text(vm.trackAlbum)
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(.white.opacity(0.42))
                    .lineLimit(1)
            }
            Spacer()
            Menu {
                Button {
                    showQueue = true
                } label: {
                    Label("播放列表", systemImage: "list.bullet")
                }
                Button {
                    vm.retry()
                } label: {
                    Label("重新加载", systemImage: "arrow.clockwise")
                }
                Button(role: .destructive) {
                    vm.stop()
                    onClose()
                    dismiss()
                } label: {
                    Label("停止播放", systemImage: "stop.fill")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(AnimeFont.fixed(size: 17))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.10), in: Circle())
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    private var artworkView: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, 360)
            ZStack {
                if let artwork = vm.artworkImage {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .frame(width: side, height: side)
                        .clipped()
                } else {
                    LinearGradient(colors: [AnimeColor.purple, AnimeColor.blue, Color.black],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(width: side, height: side)
                    .overlay {
                        Image(systemName: "music.note")
                            .font(AnimeFont.fixed(size: 72))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            }
            .id(vm.currentIndex)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.55), radius: 28, x: 0, y: 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
    }

    private var trackInfo: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(vm.trackTitle)
                    .font(AnimeFont.fixed(size: 21))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                HStack(spacing: 4) {
                    if !currentTrackArtistName.isEmpty {
                        Button {
                            openCurrentArtist()
                        } label: {
                            Text(currentTrackArtistName)
                                .font(AnimeFont.fixed(size: 14))
                                .foregroundStyle(.white.opacity(0.86))
                                .underline()
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(request.name)
                            .font(AnimeFont.fixed(size: 14))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                    }
                    if !vm.trackAlbum.isEmpty {
                        Text("· \(vm.trackAlbum)")
                            .font(AnimeFont.fixed(size: 14))
                            .foregroundStyle(.white.opacity(0.52))
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 4)
            if let song = currentNeteaseSong {
                let favorited = favorites.isFavorite(song.id)
                Button {
                    favorites.toggle(song)
                } label: {
                    Image(systemName: favorited ? "heart.fill" : "heart")
                        .font(AnimeFont.fixed(size: 20))
                        .foregroundStyle(favorited ? AnimeColor.pink : Color.white.opacity(0.8))
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(favorited ? L("已收藏") : L("收藏"))
            }
            if vm.isLoading {
                ProgressView().tint(.white)
            }
        }
    }

    private var progressSection: some View {
        VStack(spacing: 4) {
            MusicProgressBar(value: scrubValue ?? vm.currentTime,
                             total: max(vm.duration, 0.01),
                             onEditingChanged: { editing in
                                 if !editing {
                                     let target = scrubValue ?? vm.currentTime
                                     vm.seek(to: target)
                                     scrubValue = nil
                                 }
                             },
                             onChanged: { value in
                                 scrubValue = value
                             })
            HStack {
                Text(timeText(scrubValue ?? vm.currentTime))
                    .font(AnimeFont.fixed(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                Text("-" + timeText(max(0, vm.duration - (scrubValue ?? vm.currentTime))))
                    .font(AnimeFont.fixed(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }

    private var controlsRow: some View {
        HStack(spacing: 30) {
            Button { vm.toggleShuffle() } label: {
                Image(systemName: "shuffle")
                    .font(AnimeFont.fixed(size: 18))
                    .foregroundStyle(vm.shuffle ? .white : .white.opacity(0.42))
                    .frame(width: 34, height: 44)
            }
            .buttonStyle(.plain)

            Button { vm.previous() } label: {
                Image(systemName: "backward.fill")
                    .font(AnimeFont.fixed(size: 28))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)

            Button {
                if vm.duration > 0 || vm.errorText == nil { vm.togglePlay() }
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 72, height: 72)
                        .shadow(color: .black.opacity(0.35), radius: 12, x: 0, y: 6)
                    if vm.isLoading {
                        ProgressView().tint(.black)
                    } else {
                        Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                            .font(AnimeFont.fixed(size: 28))
                            .foregroundStyle(.black)
                            .offset(x: vm.isPlaying ? 0 : 2)
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(vm.isLoading)

            Button { vm.next(auto: false) } label: {
                Image(systemName: "forward.fill")
                    .font(AnimeFont.fixed(size: 28))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)

            Button { vm.cycleRepeat() } label: {
                Image(systemName: vm.repeatMode.icon)
                    .font(AnimeFont.fixed(size: 18))
                    .foregroundStyle(vm.repeatMode == .off ? .white.opacity(0.42) : .white)
                    .frame(width: 34, height: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var lyricsPanel: some View {
        if vm.lyrics.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "quote.bubble")
                    .font(AnimeFont.fixed(size: 34))
                    .foregroundStyle(.white.opacity(0.35))
                Text(vm.isLoading ? "歌词加载中…" : "暂无歌词")
                    .font(AnimeFont.fixed(size: 15))
                    .foregroundStyle(.white.opacity(0.58))
                Text("纯音乐或该歌曲暂未提供歌词")
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(.white.opacity(0.32))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(vm.lyrics.enumerated()), id: \.element.id) { index, line in
                            let active = index == vm.currentLyricIndex
                            Button {
                                vm.seek(to: line.time)
                            } label: {
                                Text(line.text)
                                    .font(AnimeFont.fixed(size: active ? 23 : 19))
                                    .foregroundStyle(active ? .white : .white.opacity(0.36))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .multilineTextAlignment(.leading)
                                    .lineSpacing(3)
                                    .animation(.easeInOut(duration: 0.2), value: active)
                            }
                            .buttonStyle(.plain)
                            .id(line.id)
                        }
                    }
                    .padding(.vertical, 36)
                }
                .onAppear {
                    if let idx = vm.currentLyricIndex, vm.lyrics.indices.contains(idx) {
                        proxy.scrollTo(vm.lyrics[idx].id, anchor: .center)
                    }
                }
                .onChange(of: vm.currentLyricIndex) { newValue in
                    guard let idx = newValue, vm.lyrics.indices.contains(idx) else { return }
                    withAnimation(.easeInOut(duration: 0.28)) {
                        proxy.scrollTo(vm.lyrics[idx].id, anchor: .center)
                    }
                }
            }
        }
    }

    private var bottomBar: some View {
        HStack {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { showLyrics.toggle() }
            } label: {
                Image(systemName: showLyrics ? "quote.bubble.fill" : "quote.bubble")
                    .font(AnimeFont.fixed(size: 18))
                    .foregroundStyle(showLyrics ? .white : .white.opacity(0.75))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            Spacer()
            HStack(spacing: 4) {
                if let song = currentNeteaseSong {
                    Button {
                        commentTarget = song
                    } label: {
                        Image(systemName: "text.bubble")
                            .font(AnimeFont.fixed(size: 18))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("查看评论"))
                }
                Button { showQueue = true } label: {
                    Image(systemName: "list.bullet")
                        .font(AnimeFont.fixed(size: 18))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                AnimeAirPlayButton()
                    .frame(width: 36, height: 36)
            }
        }
        .overlay(alignment: .center) {
            if let errorText = vm.errorText {
                VStack(spacing: 8) {
                    Text(errorText)
                        .font(AnimeFont.fixed(size: 11))
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                    Button("重试") { vm.retry() }
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.16), in: Capsule())
                }
                .padding(12)
                .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 24)
            }
        }
    }

    private var queueSheet: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemBackground).ignoresSafeArea()
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(request.source.episodes.enumerated()), id: \.offset) { index, name in
                            Button {
                                vm.playTrack(at: index)
                                showQueue = false
                            } label: {
                                HStack(spacing: 12) {
                                    Group {
                                        if index == vm.currentIndex {
                                            Image(systemName: vm.isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                                                .foregroundStyle(AnimeColor.pink)
                                        } else {
                                            Text("\(index + 1)")
                                                .foregroundStyle(Color.primary.opacity(0.38))
                                        }
                                    }
                                    .font(AnimeFont.fixed(size: 13))
                                    .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(name)
                                            .font(AnimeFont.fixed(size: 14))
                                            .foregroundStyle(index == vm.currentIndex ? AnimeColor.pink : Color.primary.opacity(0.88))
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        if index == vm.currentIndex {
                                            Text("正在播放")
                                                .font(AnimeFont.fixed(size: 11))
                                                .foregroundStyle(Color.primary.opacity(0.45))
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Divider().padding(.leading, 54)
                        }
                    }
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("播放列表（\(request.source.episodes.count)）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { showQueue = false }
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(AnimeColor.pink)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// 首页滚动状态：迷你播放器收起为圆形
final class MusicDockState: ObservableObject {
    static let shared = MusicDockState()
    @Published var compact = false
}

/// 底部 Dock 上方的迷你音乐播放器（音乐退出全屏后继续播放）
struct MusicMiniPlayerView: View {
    @ObservedObject var vm: MusicPlayerViewModel
    var onTap: () -> Void


    var body: some View {
        // 与中文模式保持一致：封面在左、歌曲信息居中偏左、播放控制固定在右，不随语言方向镜像
        HStack(spacing: 8) {
            Button(action: onTap) {
                HStack(spacing: 10) {
                    ZStack {
                        if let artwork = vm.artworkImage {
                            Image(uiImage: artwork)
                                .resizable()
                                .scaledToFill()
                        } else {
                            LinearGradient(colors: [AnimeColor.purple, AnimeColor.blue],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                                .overlay {
                                    Image(systemName: "music.note")
                                        .font(AnimeFont.fixed(size: 15))
                                        .foregroundStyle(.white.opacity(0.8))
                                }
                        }
                    }
                    .frame(width: 42, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(vm.trackTitle)
                            .font(AnimeFont.fixed(size: 13))
                            .foregroundStyle(Color.primary.opacity(0.92))
                            .lineLimit(1)
                        Text(vm.request.name)
                            .font(AnimeFont.fixed(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.52))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                vm.previous()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.75))
                    .frame(width: 28, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                vm.togglePlay()
            } label: {
                Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                    .font(AnimeFont.fixed(size: 16))
                    .foregroundStyle(Color.primary.opacity(0.88))
                    .frame(width: 36, height: 36)
                    .contentShape(Circle())
                    .background(Color.primary.opacity(0.07), in: Circle())
            }
            .buttonStyle(.plain)

            Button {
                vm.next(auto: false)
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.75))
                    .frame(width: 28, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .contentShape(Capsule(style: .continuous))
        .glassCompat(in: Capsule(style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 16, x: 0, y: 7)
        .environment(\.font, AnimeFont.fixed(size: 15))
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// 收起状态：Dock 右侧圆形封面按钮（Apple Music 风格）
struct MusicMiniPlayerCircle: View {
    @ObservedObject var vm: MusicPlayerViewModel
    var onTap: () -> Void

    @State private var accumulatedAngle: Double = 0
    @State private var spinStart: Date?
    private let secondsPerTurn: Double = 10

    var body: some View {
        Button(action: onTap) {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !vm.isPlaying)) { context in
                artwork
                    .rotationEffect(.degrees(angle(at: context.date)))
            }
            .frame(width: 52, height: 52)
            .clipShape(Circle())
            .overlay {
                Circle().strokeBorder(Color.white.opacity(0.75), lineWidth: 1.5)
            }
            .shadow(color: .black.opacity(0.28), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .onAppear { syncSpinState() }
        .onChange(of: vm.isPlaying) { _ in syncSpinState() }
    }

    private var artwork: some View {
        ZStack {
            if let image = vm.artworkImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(colors: [AnimeColor.purple, AnimeColor.blue],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay {
                        Image(systemName: "music.note")
                            .font(AnimeFont.fixed(size: 18))
                            .foregroundStyle(.white.opacity(0.85))
                    }
            }
        }
        .frame(width: 52, height: 52)
    }

    private func angle(at date: Date) -> Double {
        let base = accumulatedAngle.truncatingRemainder(dividingBy: 360)
        guard vm.isPlaying, let start = spinStart else { return base }
        let elapsed = date.timeIntervalSince(start)
        return (base + elapsed * 360.0 / secondsPerTurn).truncatingRemainder(dividingBy: 360)
    }

    private func syncSpinState() {
        if vm.isPlaying {
            if spinStart == nil { spinStart = Date() }
        } else if let start = spinStart {
            let elapsed = Date().timeIntervalSince(start)
            accumulatedAngle = (accumulatedAngle + elapsed * 360.0 / secondsPerTurn).truncatingRemainder(dividingBy: 360)
            spinStart = nil
        }
    }
}

/// Apple Music 风格细进度条：无大圆点滑块，整条区域可拖动/点击定位
private struct MusicProgressBar: View {
    let value: Double
    let total: Double
    let onEditingChanged: (Bool) -> Void
    let onChanged: (Double) -> Void

    @Environment(\.layoutDirection) private var layoutDirection
    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let ratio = min(1, max(0, value / max(total, 0.01)))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.24))
                    .frame(height: 4)
                Capsule()
                    .fill(Color.white)
                    .frame(width: max(0, width * ratio), height: 4)
            }
            .frame(maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { g in
                        if !dragging {
                            dragging = true
                            onEditingChanged(true)
                        }
                        let raw = min(1, max(0, g.location.x / width))
                        let r = raw
                        onChanged(r * total)
                    }
                    .onEnded { _ in
                        dragging = false
                        onEditingChanged(false)
                    }
            )
        }
        .frame(height: 26)
    }
}
