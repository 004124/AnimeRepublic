// build 1.8.63: per-track artwork and playlist mini player
import SwiftUI
import UIKit

// MARK: - 歌单详情（全屏沉浸式 Banner 大图 + 无缝黑色内容区）

struct NeteasePlaylistSongsView: View {
    let playlist: NeteasePlaylist

    @ObservedObject private var session = NeteaseSession.shared
    @ObservedObject private var music = MusicPlayerViewModel.shared
    @ObservedObject private var favorites = MusicFavoritesStore.shared
    @EnvironmentObject private var library: AnimeLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var songs: [NeteaseSong] = []
    @State private var title = ""
    @State private var playCount = 0
    @State private var creator = ""
    @State private var creatorAvatar = ""
    @State private var loading = true
    @State private var errorText: String?
    @State private var musicRequest: MusicPlayRequest?
    @State private var commentSong: NeteaseSong?
    @State private var liked = false
    @State private var showShare = false
    @State private var sortDescending = false
    @State private var freeOnly = false
    @State private var bannerImage: UIImage?
    @State private var showNowPlaying = false

    private var topSafeInset: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.top ?? 47
    }

    private var displayTitle: String {
        if isLocalFavorites { return L("你的最爱") }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? (playlist.name.isEmpty ? L("我喜欢的音乐") : playlist.name) : t
    }

    private var isLocalFavorites: Bool {
        playlist.id == MusicFavoritesStore.localPlaylistID
    }

    private var displayCreator: String {
        if isLocalFavorites { return "GreasyTV" }
        let c = creator.trimmingCharacters(in: .whitespacesAndNewlines)
        if !c.isEmpty { return c }
        return playlist.creator.isEmpty ? L("网易云音乐") : playlist.creator
    }

    private var displayAvatar: String {
        if isLocalFavorites { return "" }
        if !creatorAvatar.isEmpty { return creatorAvatar }
        if creator.isEmpty || creator == session.profile?.nickname {
            return session.profile?.avatarUrl ?? ""
        }
        return ""
    }

    private var bannerURL: String {
        if let first = songs.first?.pic, !first.isEmpty { return first }
        return playlist.cover
    }

    private var displayedSongs: [NeteaseSong] {
        var list = songs
        if freeOnly { list = list.filter { $0.fee != 1 } }
        if sortDescending { list = Array(list.reversed()) }
        return list
    }

    private var durationText: String {
        let seconds = songs.reduce(0.0) { $0 + Double(max(0, $1.duration)) } / 1000.0
        guard seconds > 0 else { return L("暂无时长") }
        let minutes = Int(seconds / 60)
        if minutes >= 60 {
            return "\(minutes / 60) 小时 \(minutes % 60) 分钟"
        }
        return "\(max(1, minutes)) 分钟"
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Color.black.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    ZStack(alignment: .top) {
                        heroBackdrop(width: geo.size.width, height: max(680, geo.size.height))
                        VStack(spacing: 14) {
                            Spacer().frame(height: max(225, geo.size.height * 0.27))
                            bannerInfo
                            songListSection
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, music.hasSession ? 104 : 44)
                    }
                    .frame(width: geo.size.width, alignment: .top)
                }
                .ignoresSafeArea(edges: [.top, .bottom])
                .clipped()

                topNav
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea(edges: [.top, .bottom])
        .background(Color.black)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if music.hasSession {
                MusicMiniPlayerView(vm: music) {
                    showNowPlaying = true
                }
                .padding(.horizontal, 16)
                // 歌单详情没有底部 TabBar：播放器直接停在首页 TabBar 所在位置（底部安全区上方 6pt）
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.72).ignoresSafeArea(edges: .bottom))
            }
        }
        .preferredColorScheme(.dark)
        .environment(\.font, AnimeFont.fixed(size: 15))
        .task { await load() }
        .task(id: bannerURL) {
            guard !bannerURL.isEmpty else { bannerImage = nil; return }
            let image = await AnimeImageLoader.shared.load(bannerURL, maxPixel: 1200)
            bannerImage = image
        }
        .sheet(isPresented: $showShare) {
            ActivityView(items: ["\(displayTitle) - \(displayCreator)"])
        }
        .sheet(item: $commentSong) { song in
            NeteaseCommentsSheet(song: song)
        }
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environmentObject(library)
                .environment(\.layoutDirection, .leftToRight)
        }
        .fullScreenCover(isPresented: $showNowPlaying) {
            if music.hasSession {
                MusicPlayerView(request: music.request, onClose: { showNowPlaying = false })
                    .environmentObject(library)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
    }

    // MARK: 全屏头部大图

    private func heroBackdrop(width: CGFloat, height: CGFloat) -> some View {
        let mainHeight = min(max(height * 0.56, 380), 560)
        return ZStack(alignment: .top) {
            Color.black

            if let bannerImage {
                // 底部模糊延伸
                Image(uiImage: bannerImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
                    .blur(radius: 46)
                    .opacity(0.58)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .clear, location: 0.30),
                                .init(color: .black, location: 0.48),
                                .init(color: .black.opacity(0.55), location: 0.72),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    )

                // 顶部清晰大图：从屏幕最顶端开始，底部渐隐
                Image(uiImage: bannerImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: mainHeight)
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.60),
                                .init(color: .black.opacity(0.55), location: 0.82),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
            }

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: Color.black.opacity(0.10), location: 0.28),
                    .init(color: Color.black.opacity(0.62), location: 0.50),
                    .init(color: Color.black.opacity(0.94), location: 0.66),
                    .init(color: Color.black, location: 0.76),
                    .init(color: Color.black, location: 1.0)
                ],
                startPoint: .top, endPoint: .bottom
            )
            .frame(width: width, height: height)
            .allowsHitTesting(false)
        }
        .frame(width: width, height: height)
        .clipped()
    }

    // MARK: 顶部导航

    private var topNav: some View {
        HStack(spacing: 12) {
            AnimeNavCircleButton(icon: "chevron.left", liquidGlass: true) {
                dismiss()
            }

            Spacer()

            Menu {
                Button {
                    Task { await load() }
                } label: {
                    Label(L("刷新歌单"), systemImage: "arrow.clockwise")
                }
                Button {
                    showShare = true
                } label: {
                    Label(L("分享歌单"), systemImage: "square.and.arrow.up")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(AnimeFont.fixed(size: 17))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
            }
            .glassCompat(in: .circle)
            .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 5)
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 16)
        .padding(.top, topSafeInset + 6)
    }

    // MARK: Banner 信息与按钮

    private var bannerInfo: some View {
        VStack(spacing: 12) {
            Text(displayTitle)
                .font(AnimeFont.fixed(size: 26))
                .fontWeight(.bold)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.78)
                .shadow(color: .black.opacity(0.45), radius: 10, y: 3)
                .padding(.horizontal, 6)

            HStack(spacing: 6) {
                NeteaseAvatarView(urlString: displayAvatar, size: 22)
                Text(displayCreator)
                    .font(AnimeFont.fixed(size: 12.5))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                Image(systemName: "checkmark.seal.fill")
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color(red: 0.32, green: 0.58, blue: 1.0))
                Text("·")
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(.white.opacity(0.45))
                Text("\(formatCount(playCount)) \(L("次播放"))")
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.68))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            HStack(spacing: 14) {
                Button {
                    liked.toggle()
                } label: {
                    Image(systemName: liked ? "heart.fill" : "heart")
                        .font(AnimeFont.fixed(size: 18))
                        .foregroundStyle(liked ? .white : .white.opacity(0.9))
                        .frame(width: 48, height: 48)
                        .background(liked ? AnimeColor.pink.opacity(0.88) : Color.white.opacity(0.12), in: Circle())
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(liked ? L("已收藏") : L("收藏"))

                Button {
                    playAll()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "play.fill")
                            .font(AnimeFont.fixed(size: 15))
                        Text(L("播放全部"))
                            .font(AnimeFont.fixed(size: 16))
                            .fontWeight(.bold)
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Color.white, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
                    .shadow(color: .black.opacity(songs.isEmpty ? 0 : 0.30), radius: 12, x: 0, y: 6)
                }
                .buttonStyle(.plain)
                .disabled(songs.isEmpty)
                .opacity(songs.isEmpty ? 0.5 : 1)

                Button {
                    if let first = displayedSongs.first {
                        commentSong = first
                    }
                } label: {
                    Image(systemName: "text.bubble")
                        .font(AnimeFont.fixed(size: 18))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 48, height: 48)
                        .background(Color.white.opacity(0.12), in: Circle())
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .disabled(displayedSongs.isEmpty)
                .accessibilityLabel(L("评论"))
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 歌曲列表（无卡片边框）

    @ViewBuilder
    private var songListSection: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                Text("\(songs.count) \(L("首歌曲")) · \(durationText)")
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                Menu {
                    Button {
                        freeOnly = false
                    } label: {
                        HStack {
                            Text(L("全部歌曲"))
                            if !freeOnly { Image(systemName: "checkmark") }
                        }
                    }
                    Button {
                        freeOnly = true
                    } label: {
                        HStack {
                            Text(L("仅免费歌曲"))
                            if freeOnly { Image(systemName: "checkmark") }
                        }
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.08), in: Circle())
                }

                Button {
                    sortDescending.toggle()
                } label: {
                    Image(systemName: sortDescending ? "arrow.up" : "arrow.down")
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
            .padding(.bottom, 4)

            if loading && songs.isEmpty {
                VStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text(L("正在加载歌曲…"))
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else if let errorText, songs.isEmpty {
                VStack(spacing: 12) {
                    Text(errorText)
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                    Button(L("重试")) { Task { await load() } }
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.14), in: Capsule())
                        .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else if displayedSongs.isEmpty {
                Text(L("暂无歌曲"))
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white.opacity(0.48))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(displayedSongs.enumerated()), id: \.element.id) { index, song in
                        Button {
                            play(startIndex: index)
                        } label: {
                            songRow(index: index, song: song)
                        }
                        .buttonStyle(.plain)

                        if index < displayedSongs.count - 1 {
                            Rectangle()
                                .fill(Color.white.opacity(0.06))
                                .frame(height: 0.6)
                                .padding(.leading, 60)
                        }
                    }
                }
            }
        }
    }

    private func songRow(index: Int, song: NeteaseSong) -> some View {
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(AnimeFont.fixed(size: 11.5))
                .foregroundStyle(.white.opacity(0.40))
                .frame(width: 20, alignment: .leading)

            NeteaseSquareCover(urlString: song.pic, corner: 8)
                .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(song.name)
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                    if song.fee == 1 {
                        Text("VIP")
                            .font(AnimeFont.fixed(size: 8))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.82), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                    }
                }
                Text(song.artist.isEmpty ? L("未知歌手") : song.artist)
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(.white.opacity(0.48))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(durationString(song.duration))
                .font(AnimeFont.fixed(size: 10.5))
                .foregroundStyle(.white.opacity(0.40))
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    // MARK: 操作

    private func playAll() {
        guard let req = makeNeteaseMusicRequest(songs: displayedSongs, startIndex: 0) else { return }
        musicRequest = req
    }

    private func play(startIndex: Int) {
        guard let req = makeNeteaseMusicRequest(songs: displayedSongs, startIndex: startIndex) else { return }
        musicRequest = req
    }

    private func load() async {
        await MainActor.run {
            loading = true
            errorText = nil
        }
        if isLocalFavorites {
            let list = favorites.songs.map { $0.neteaseSong }
            await MainActor.run {
                songs = list
                title = L("你的最爱")
                playCount = 0
                creator = "GreasyTV"
                creatorAvatar = ""
                liked = true
                loading = false
                errorText = nil
            }
            if let firstURL = list.first?.pic, !firstURL.isEmpty {
                let image = await AnimeImageLoader.shared.load(firstURL, maxPixel: 1200)
                await MainActor.run {
                    if bannerImage == nil { bannerImage = image }
                }
            }
            await prefetchCovers(list)
            return
        }
        do {
            let res = try await session.playlistSongs(id: playlist.id)
            await MainActor.run {
                songs = res.songs
                if !res.name.isEmpty { title = res.name }
                playCount = res.playCount
                if !res.creator.isEmpty { creator = res.creator }
                creatorAvatar = res.creatorAvatar
                loading = false
            }
            // 立即加载第一首歌曲大图作为 Banner
            if let firstURL = res.songs.first?.pic, !firstURL.isEmpty {
                let image = await AnimeImageLoader.shared.load(firstURL, maxPixel: 1200)
                await MainActor.run {
                    if bannerImage == nil { bannerImage = image }
                }
            }
            // 并行预取列表封面（与 NeteaseSquareCover 相同的 360px 缓存键）
            await prefetchCovers(res.songs)
        } catch {
            await MainActor.run {
                errorText = error.localizedDescription
                loading = false
            }
        }
    }

    private func prefetchCovers(_ list: [NeteaseSong]) async {
        await withTaskGroup(of: Void.self) { group in
            for song in list.prefix(12) where !song.pic.isEmpty {
                group.addTask {
                    _ = await AnimeImageLoader.shared.load(song.pic, maxPixel: 360)
                }
            }
        }
    }

    private func formatCount(_ value: Int) -> String {
        if value >= 100000000 { return String(format: "%.1f亿", Double(value) / 100000000.0) }
        if value >= 10000 { return String(format: "%.1f万", Double(value) / 10000.0) }
        return "\(value)"
    }

    private func durationString(_ ms: Int) -> String {
        let total = max(0, ms) / 1000
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
