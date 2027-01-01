import SwiftUI
import UIKit

// MARK: - 音乐页（网易云音乐在线搜索 / 试听 / 评论 / 账号登录）

// MARK: - 本地收藏音乐（最近收藏歌单）

struct FavoriteMusicSong: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var artist: String
    var album: String
    var pic: String
    var duration: Int
    var fee: Int
    var artistId: String
    var addedAt: Double

    init(song: NeteaseSong) {
        id = song.id
        name = song.name
        artist = song.artist
        album = song.album
        pic = song.pic
        duration = song.duration
        fee = song.fee
        artistId = song.artistId
        addedAt = Date().timeIntervalSince1970
    }

    var neteaseSong: NeteaseSong {
        NeteaseSong(id: id, name: name, artist: artist, album: album, pic: pic,
                    duration: duration, fee: fee, artistId: artistId)
    }
}

final class MusicFavoritesStore: ObservableObject {
    static let shared = MusicFavoritesStore()
    static let localPlaylistID = "local-favorites"
    private static let songsKey = "anime.music.favoriteSongs"
    private static let playlistKey = "anime.music.recentFavoritesPlaylistCreated"

    @Published private(set) var songs: [FavoriteMusicSong] = []
    @Published private(set) var hasRecentPlaylist = false

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.songsKey),
           let list = try? JSONDecoder().decode([FavoriteMusicSong].self, from: data) {
            songs = list
        }
        hasRecentPlaylist = UserDefaults.standard.bool(forKey: Self.playlistKey) || !songs.isEmpty
    }

    func isFavorite(_ songID: String) -> Bool {
        songs.contains { $0.id == songID }
    }

    func toggle(_ song: NeteaseSong) {
        if isFavorite(song.id) {
            remove(songID: song.id)
        } else {
            add(song)
        }
    }

    func add(_ song: NeteaseSong) {
        guard !isFavorite(song.id) else { return }
        songs.insert(FavoriteMusicSong(song: song), at: 0)
        hasRecentPlaylist = true
        save()
    }

    func remove(songID: String) {
        songs.removeAll { $0.id == songID }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(songs) {
            UserDefaults.standard.set(data, forKey: Self.songsKey)
        }
        UserDefaults.standard.set(hasRecentPlaylist, forKey: Self.playlistKey)
    }
}

struct AnimeMusicView: View {
    @ObservedObject private var session = NeteaseSession.shared
    @ObservedObject private var favorites = MusicFavoritesStore.shared
    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter

    @State private var recommendSongs: [NeteaseSong] = []
    @State private var loadingRecommend = false
    @State private var recommendError: String?
    @State private var recommendPlaylists: [NeteasePlaylist] = []
    @State private var loadingRecommendPlaylists = false

    @State private var musicRequest: MusicPlayRequest?
    @State private var selectedPlaylist: NeteasePlaylist?
    @State private var showSearch = false
    @State private var didLoad = false

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        header
                        searchEntry
                        if favorites.hasRecentPlaylist {
                            favoritePlaylistSection
                        }
                        recommendedPlaylistSection
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
                .refreshable {
                    await loadRecommend()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .environment(\.font, AnimeFont.fixed(size: 15))
        .task {
            if !didLoad {
                didLoad = true
                await loadRecommend()
                if session.isLoggedIn {
                    await session.refreshProfile()
                }
            }
        }
        .task(id: session.isLoggedIn) {
            guard didLoad else { return }
            if session.isLoggedIn {
                await session.refreshProfile()
            }
        }
        .fullScreenCover(isPresented: $showSearch) {
            NeteaseMusicSearchView()
                .environmentObject(library)
        }
        .fullScreenCover(item: $selectedPlaylist) { playlist in
            NeteasePlaylistSongsView(playlist: playlist)
                .environmentObject(library)
        }
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environmentObject(library)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("音乐"))
                    .font(AnimeFont.fixed(size: 26))
                    .foregroundStyle(Color.primary)
                Text(session.isLoggedIn ? L("网易云音乐") : L("网易云音乐 · 在线搜索试听"))
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.48))
            }
            Spacer(minLength: 0)
            if !session.isLoggedIn {
                HStack(spacing: 5) {
                    Image(systemName: "music.note")
                    Text(L("后台未配置 Cookie"))
                }
                .font(AnimeFont.fixed(size: 11.5))
                .foregroundStyle(Color.primary.opacity(0.5))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Color.primary.opacity(0.06), in: Capsule())
            }
        }
        .padding(.top, 4)
    }

    // MARK: 搜索入口（进入独立搜索页）

    private var searchEntry: some View {
        Button {
            showSearch = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(AnimeColor.blue)
                Text(L("搜索歌曲 / 歌手 / 专辑"))
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(Color.primary.opacity(0.48))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.3))
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: 我的歌单

    private var favoritePlaylistSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L("我的歌单"), systemImage: "music.note.list")
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(Color.primary.opacity(0.9))
                Spacer()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    Button {
                        selectedPlaylist = NeteasePlaylist(
                            id: MusicFavoritesStore.localPlaylistID,
                            name: L("你的最爱"),
                            cover: favorites.songs.first?.pic ?? "",
                            trackCount: favorites.songs.count,
                            creator: "GreasyTV"
                        )
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Group {
                                if let first = favorites.songs.first, !first.pic.isEmpty {
                                    NeteaseCoverView(urlString: first.pic, size: 112, corner: 12)
                                } else {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(LinearGradient(colors: [AnimeColor.pink, AnimeColor.purple],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 112, height: 112)
                                        .overlay {
                                            Image(systemName: "heart.fill")
                                                .font(AnimeFont.fixed(size: 34))
                                                .foregroundStyle(.white.opacity(0.9))
                                        }
                                }
                            }
                            Text(L("你的最爱"))
                                .font(AnimeFont.fixed(size: 11.5))
                                .foregroundStyle(Color.primary.opacity(0.85))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .frame(width: 112, alignment: .leading)
                            Text(String(format: L("%d 首"), favorites.songs.count))
                                .font(AnimeFont.fixed(size: 10))
                                .foregroundStyle(Color.primary.opacity(0.42))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 推荐歌单

    private var recommendedPlaylistSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L("推荐歌单"), systemImage: "square.stack.fill")
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(Color.primary.opacity(0.9))
                Spacer()
                if loadingRecommendPlaylists {
                    ProgressView()
                } else {
                    Button {
                        Task { await loadRecommend() }
                    } label: {
                        Label(L("换一批"), systemImage: "arrow.clockwise")
                            .font(AnimeFont.fixed(size: 11.5))
                            .foregroundStyle(AnimeColor.blue)
                    }
                    .buttonStyle(.plain)
                }
            }
            if recommendPlaylists.isEmpty {
                if !loadingRecommendPlaylists {
                    Text(L("暂无推荐歌单"))
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(Color.primary.opacity(0.42))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(recommendPlaylists) { list in
                            Button {
                                selectedPlaylist = list
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    NeteaseCoverView(urlString: list.cover, size: 112, corner: 12)
                                    Text(list.name)
                                        .font(AnimeFont.fixed(size: 11.5))
                                        .foregroundStyle(Color.primary.opacity(0.85))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                        .frame(width: 112, alignment: .leading)
                                    Text(String(format: L("%d 首"), list.trackCount))
                                        .font(AnimeFont.fixed(size: 10))
                                        .foregroundStyle(Color.primary.opacity(0.42))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: 热门推荐

    @ViewBuilder
    private var content: some View {
        if loadingRecommend && recommendSongs.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text(L("正在加载热门推荐…"))
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.5))
            }
            .padding(.top, 42)
        } else if let recommendError, recommendSongs.isEmpty {
            VStack(spacing: 10) {
                Text(recommendError)
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.55))
                    .multilineTextAlignment(.center)
                Button(L("重新加载")) { Task { await loadRecommend() } }
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(AnimeColor.blue)
                    .buttonStyle(.plain)
            }
            .padding(.top, 36)
        } else if recommendSongs.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "music.note.list")
                    .font(AnimeFont.fixed(size: 30))
                    .foregroundStyle(Color.primary.opacity(0.28))
                Text(L("暂无推荐歌曲"))
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.5))
            }
            .padding(.top, 36)
        } else {
            VStack(spacing: 10) {
                HStack {
                    Label(L("热门推荐"), systemImage: "flame.fill")
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(Color.primary.opacity(0.9))
                    Spacer()
                    Button {
                        Task { await loadRecommend() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(AnimeFont.fixed(size: 13))
                            .foregroundStyle(AnimeColor.blue)
                    }
                    .buttonStyle(.plain)
                }
                NeteaseSongGrid(songs: recommendSongs) { song in
                    musicRequest = makeNeteaseMusicRequest(song)
                }
            }
        }
    }

    private func loadRecommend() async {
        await MainActor.run {
            loadingRecommend = true
            recommendError = nil
            loadingRecommendPlaylists = true
        }
        do {
            let list = try await session.recommendSongs(limit: 50)
            await MainActor.run {
                recommendSongs = Array(list.shuffled().prefix(20))
                loadingRecommend = false
            }
        } catch {
            await MainActor.run {
                recommendError = error.localizedDescription
                loadingRecommend = false
            }
        }
        do {
            let lists = try await session.recommendPlaylists(limit: 12)
            await MainActor.run {
                recommendPlaylists = lists
                loadingRecommendPlaylists = false
            }
        } catch {
            await MainActor.run { loadingRecommendPlaylists = false }
        }
    }

}

// MARK: - 最近收藏歌单

struct FavoriteSongsView: View {
    @ObservedObject private var favorites = MusicFavoritesStore.shared
    @EnvironmentObject private var library: AnimeLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var musicRequest: MusicPlayRequest?

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                if favorites.songs.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "heart")
                            .font(AnimeFont.fixed(size: 34))
                            .foregroundStyle(Color.primary.opacity(0.28))
                        Text(L("还没有收藏的音乐"))
                            .font(AnimeFont.fixed(size: 13.5))
                            .foregroundStyle(Color.primary.opacity(0.5))
                    }
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(favorites.songs.enumerated()), id: \.element.id) { index, fav in
                                HStack(spacing: 10) {
                                    Button {
                                        musicRequest = makeNeteaseMusicRequest(songs: favorites.songs.map { $0.neteaseSong }, startIndex: index)
                                    } label: {
                                        HStack(spacing: 10) {
                                            NeteaseCoverView(urlString: fav.pic, size: 46, corner: 9)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(fav.name)
                                                    .font(AnimeFont.fixed(size: 14))
                                                    .foregroundStyle(Color.primary.opacity(0.9))
                                                    .lineLimit(1)
                                                Text(fav.artist)
                                                    .font(AnimeFont.fixed(size: 12))
                                                    .foregroundStyle(Color.primary.opacity(0.5))
                                                    .lineLimit(1)
                                            }
                                            Spacer(minLength: 0)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        favorites.remove(songID: fav.id)
                                    } label: {
                                        Image(systemName: "heart.fill")
                                            .font(AnimeFont.fixed(size: 16))
                                            .foregroundStyle(AnimeColor.pink)
                                            .frame(width: 38, height: 38)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(L("取消收藏"))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                Divider().padding(.leading, 70)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            .navigationTitle(L("最近收藏"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("关闭")) { dismiss() }
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(AnimeColor.blue)
                }
            }
        }
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environmentObject(library)
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}

// MARK: - 评论弹层

struct NeteaseCommentsSheet: View {
    let song: NeteaseSong

    @ObservedObject private var session = NeteaseSession.shared
    @Environment(\.dismiss) private var dismiss
    @State private var comments: [NeteaseComment] = []
    @State private var loading = true
    @State private var errorText: String?
    @State private var commentText = ""
    @State private var replyTarget: NeteaseComment?
    @State private var sending = false
    @State private var sendError: String?
    @FocusState private var inputFocused: Bool

    private let topics = ["话题", "耳机常驻歌曲", "一听前奏就红心", "科普时间"]

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                VStack(spacing: 0) {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                NeteaseCoverView(urlString: song.pic, size: 46, corner: 9)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.name)
                                        .font(AnimeFont.fixed(size: 15))
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)
                                    Text(song.artist)
                                        .font(AnimeFont.fixed(size: 12))
                                        .foregroundStyle(Color.primary.opacity(0.5))
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(12)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                            if loading && comments.isEmpty {
                                ProgressView()
                                    .frame(maxWidth: .infinity)
                                    .padding(.top, 50)
                            } else if let errorText, comments.isEmpty {
                                VStack(spacing: 10) {
                                    Text(errorText)
                                        .font(AnimeFont.fixed(size: 13))
                                        .foregroundStyle(Color.primary.opacity(0.55))
                                        .multilineTextAlignment(.center)
                                    Button(L("重新加载")) { Task { await load() } }
                                        .font(AnimeFont.fixed(size: 13))
                                        .foregroundStyle(AnimeColor.blue)
                                        .buttonStyle(.plain)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                            } else if comments.isEmpty {
                                Text(L("暂无评论"))
                                    .font(AnimeFont.fixed(size: 13))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                                    .frame(maxWidth: .infinity)
                                    .padding(.top, 50)
                            } else {
                                Text(String(format: L("热门评论 %d · 最新评论 %d"), comments.filter { $0.isHot }.count, comments.filter { !$0.isHot }.count))
                                    .font(AnimeFont.fixed(size: 11.5))
                                    .foregroundStyle(Color.primary.opacity(0.42))
                                    .padding(.top, 2)
                                VStack(spacing: 0) {
                                    ForEach(Array(comments.enumerated()), id: \.element.id) { index, comment in
                                        commentRow(comment)
                                        if index < comments.count - 1 {
                                            Rectangle()
                                                .fill(Color(white: 0.24))
                                                .frame(height: 0.6)
                                                .padding(.leading, 56)
                                        }
                                    }
                                }
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
                                }
                            }
                        }
                        .padding(16)
                        .padding(.bottom, 16)
                    }
                    .refreshable { await load() }

                    bottomComposer
                }
            }
            .navigationTitle(L("歌曲评论"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("关闭")) { dismiss() }
                        .font(AnimeFont.fixed(size: 14))
                }
            }
            .task {
                if comments.isEmpty { await load() }
            }
        }
        .presentationDetents([.large])
        .environment(\.font, AnimeFont.fixed(size: 15))
    }

    private var bottomComposer: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(topics.enumerated()), id: \.offset) { index, topic in
                        Button {
                            if index == 0 {
                                if commentText.isEmpty { commentText = "#话题# " }
                            } else if !commentText.contains("#\(topic)#") {
                                commentText += (commentText.isEmpty ? "" : " ") + "#\(topic)# "
                            }
                            inputFocused = true
                        } label: {
                            HStack(spacing: 4) {
                                Text(topic)
                                    .font(AnimeFont.fixed(size: 12.5))
                                    .foregroundStyle(.white)
                                if index == 0 {
                                    Image(systemName: "chevron.right")
                                        .font(AnimeFont.fixed(size: 10))
                                        .foregroundStyle(.white.opacity(0.82))
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color(white: 0.24), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            if let replyTarget {
                HStack(spacing: 6) {
                    Text("回复 @\(replyTarget.nickname)")
                        .font(AnimeFont.fixed(size: 11.5))
                        .foregroundStyle(Color.primary.opacity(0.62))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        self.replyTarget = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Color.primary.opacity(0.38))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
            }

            if let sendError {
                Text(sendError)
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(Color.red.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
            }

            HStack(spacing: 8) {
                TextField(replyTarget == nil ? L("写评论...") : "回复 @\(replyTarget?.nickname ?? "")...", text: $commentText, axis: .vertical)
                    .focused($inputFocused)
                    .lineLimit(1...3)
                    .font(AnimeFont.fixed(size: 13.5))
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))

                Button {
                    Task { await send() }
                } label: {
                    HStack(spacing: 4) {
                        if sending { ProgressView().scaleEffect(0.65).tint(.white) }
                        Text(L("发送"))
                            .font(AnimeFont.fixed(size: 13))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 38)
                    .background(commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray.opacity(0.45) : AnimeColor.blue, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(sending || commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Color(uiColor: .systemBackground).opacity(0.96))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.primary.opacity(0.06)).frame(height: 0.7)
        }
    }

    private func commentRow(_ comment: NeteaseComment) -> some View {
        HStack(alignment: .top, spacing: 10) {
            NeteaseAvatarView(urlString: comment.avatar, size: 36)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(comment.nickname)
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(Color.primary.opacity(0.9))
                        .lineLimit(1)
                    if comment.isHot {
                        Text(L("热门"))
                            .font(AnimeFont.fixed(size: 9))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    }
                    Spacer(minLength: 0)
                }
                Text(comment.content)
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(Color.primary.opacity(0.84))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Text(dateText(comment.time))
                        .font(AnimeFont.fixed(size: 10.5))
                        .foregroundStyle(Color.primary.opacity(0.36))
                    Spacer(minLength: 0)
                    Button {
                        replyTarget = comment
                        inputFocused = true
                    } label: {
                        Text(L("回复"))
                            .font(AnimeFont.fixed(size: 10.5))
                            .foregroundStyle(Color.primary.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                    HStack(spacing: 4) {
                        Image(systemName: "hand.thumbsup")
                            .font(AnimeFont.fixed(size: 10.5))
                        Text("\(comment.likedCount)")
                            .font(AnimeFont.fixed(size: 10.5))
                    }
                    .foregroundStyle(Color.primary.opacity(0.4))
                    .padding(.leading, 6)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func load() async {
        await MainActor.run {
            loading = true
            errorText = nil
        }
        do {
            let list = try await NeteaseSession.shared.comments(songId: song.id, limit: 30, offset: 0)
            await MainActor.run {
                comments = list
                loading = false
            }
        } catch {
            await MainActor.run {
                errorText = error.localizedDescription
                loading = false
            }
        }
    }

    private func send() async {
        let text = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        await MainActor.run {
            sending = true
            sendError = nil
        }
        do {
            try await session.sendComment(songId: song.id, content: text, replyCommentId: replyTarget?.id)
            await MainActor.run {
                sending = false
                commentText = ""
                replyTarget = nil
                inputFocused = false
            }
            await load()
        } catch {
            await MainActor.run {
                sending = false
                sendError = error.localizedDescription
            }
        }
    }

    private func dateText(_ ts: TimeInterval) -> String {
        guard ts > 0 else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: ts))
    }
}

// MARK: - 登录弹层

struct NeteaseLoginSheet: View {
    @ObservedObject private var session = NeteaseSession.shared
    @Environment(\.dismiss) private var dismiss

    @State private var mode = 0
    @State private var phone = "19042959942"
    @State private var password = ""
    @State private var captcha = ""
    @State private var loading = false
    @State private var errorText: String?
    @State private var sendingCode = false
    @State private var countdown = 0
    @State private var countdownTask: Task<Void, Never>?
    @State private var codeHint: String?

    @State private var qrKey = ""
    @State private var qrImage: UIImage?
    @State private var qrStatus = L("正在生成二维码…")
    @State private var qrTask: Task<Void, Never>?
    @State private var remoteBaseInput = NeteaseSession.shared.remoteBase
    @State private var cookieText = ""

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        Picker(L("登录方式"), selection: $mode) {
                            Text(L("验证码")).tag(0)
                            Text(L("密码")).tag(1)
                            Text(L("扫码")).tag(2)
                            Text(L("Cookie")).tag(3)
                        }
                        .pickerStyle(.segmented)

                        HStack(spacing: 8) {
                            Image(systemName: "server.rack")
                                .foregroundStyle(AnimeColor.blue)
                            TextField(L("自建 API 地址（可选，如 http://192.168.1.10:3000）"), text: $remoteBaseInput)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(AnimeFont.fixed(size: 12.5))
                            Button {
                                session.setRemoteBase(remoteBaseInput)
                                remoteBaseInput = session.remoteBase
                                errorText = nil
                                codeHint = session.remoteBase.isEmpty ? L("已恢复内置直连") : L("已切换到自建 API")
                            } label: {
                                Text(L("应用"))
                                    .font(AnimeFont.fixed(size: 12))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(AnimeColor.blue, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                        if mode == 0 {
                            captchaLoginForm
                        } else if mode == 1 {
                            phoneLoginForm
                        } else if mode == 2 {
                            qrLoginPanel
                        } else {
                            cookieLoginForm
                        }

                        if let errorText {
                            Text(errorText)
                                .font(AnimeFont.fixed(size: 12))
                                .foregroundStyle(Color.red.opacity(0.85))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 8)
                        }

                        if let verifyURL = session.pendingVerifyURL, let url = URL(string: verifyURL) {
                            VStack(spacing: 8) {
                                Text(L("当前网络触发网易云安全验证，可在官方页面完成验证后返回重试"))
                                    .font(AnimeFont.fixed(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.78))
                                    .multilineTextAlignment(.center)
                                Button {
                                    UIApplication.shared.open(url)
                                } label: {
                                    Label(L("打开安全验证页面"), systemImage: "safari")
                                        .font(AnimeFont.fixed(size: 13.5))
                                        .foregroundStyle(.white)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 42)
                                        .background(AnimeColor.blue, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                Button(L("我已完成验证，重试登录")) {
                                    if mode == 0 {
                                        loginWithCaptcha()
                                    } else if mode == 1 {
                                        loginPhone()
                                    } else if mode == 3 {
                                        loginWithCookie()
                                    } else {
                                        startQR()
                                    }
                                }
                                .font(AnimeFont.fixed(size: 12.5))
                                .foregroundStyle(AnimeColor.blue)
                                .buttonStyle(.plain)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity)
                            .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                    .padding(20)
                    .padding(.top, 10)
                }
            }
            .navigationTitle(L("登录网易云音乐"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("关闭")) { dismiss() }
                        .font(AnimeFont.fixed(size: 14))
                }
            }
            .onChange(of: mode) { newValue in
                errorText = nil
                codeHint = nil
                if newValue == 2 {
                    startQR()
                } else {
                    qrTask?.cancel()
                    qrTask = nil
                }
            }
            .onDisappear {
                qrTask?.cancel()
                qrTask = nil
                countdownTask?.cancel()
                countdownTask = nil
            }
        }
        .presentationDetents([.large])
    }

    private var captchaLoginForm: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "iphone")
                    .foregroundStyle(AnimeColor.blue)
                TextField(L("手机号"), text: $phone)
                    .keyboardType(.numberPad)
                    .textContentType(.telephoneNumber)
                    .font(AnimeFont.fixed(size: 14))
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 8) {
                Image(systemName: "message")
                    .foregroundStyle(AnimeColor.blue)
                TextField(L("短信验证码"), text: $captcha)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(AnimeFont.fixed(size: 14))
                Button {
                    sendCaptchaCode()
                } label: {
                    Text(sendingCode ? L("发送中…") : (countdown > 0 ? String(format: L("%ds 后重发"), countdown) : L("获取验证码")))
                        .font(AnimeFont.fixed(size: 12.5))
                        .foregroundStyle(countdown > 0 || sendingCode ? Color.primary.opacity(0.35) : AnimeColor.blue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(AnimeColor.blue.opacity(countdown > 0 || sendingCode ? 0.06 : 0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(sendingCode || countdown > 0 || phone.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            if let codeHint {
                Text(codeHint)
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(AnimeColor.blue)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                loginWithCaptcha()
            } label: {
                HStack(spacing: 8) {
                    if loading { ProgressView().tint(.white) }
                    Text(loading ? L("正在登录…") : L("验证码登录"))
                        .font(AnimeFont.fixed(size: 15))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(AnimeColor.blue.opacity(loading ? 0.6 : 1), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(loading || phone.trimmingCharacters(in: .whitespaces).isEmpty || captcha.trimmingCharacters(in: .whitespaces).isEmpty)

            Text(L("验证码将发送到上方手机号，仅用于网易云音乐登录；若提示安全验证请稍后重试或切换网络。"))
                .font(AnimeFont.fixed(size: 11))
                .foregroundStyle(Color.primary.opacity(0.4))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var cookieLoginForm: some View {
        VStack(spacing: 12) {
            Text(L("在浏览器登录 music.163.com 后，复制 Cookie 中的 MUSIC_U=...（可附带 __csrf、NMTID）粘贴到下方"))
                .font(AnimeFont.fixed(size: 11.5))
                .foregroundStyle(Color.primary.opacity(0.5))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineSpacing(3)
            TextEditor(text: $cookieText)
                .font(.system(size: 12, design: .monospaced))
                .frame(height: 120)
                .padding(8)
                .scrollContentBackground(.hidden)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    if cookieText.isEmpty {
                        Text("MUSIC_U=xxxxxxxx; __csrf=xxxxxxxx")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Color.primary.opacity(0.28))
                            .padding(.leading, 12)
                            .padding(.top, 16)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .allowsHitTesting(false)
                    }
                }
            HStack(spacing: 10) {
                Button {
                    if let value = UIPasteboard.general.string, !value.isEmpty {
                        cookieText = value
                    }
                } label: {
                    Label(L("粘贴剪贴板"), systemImage: "doc.on.clipboard")
                        .font(AnimeFont.fixed(size: 12.5))
                        .foregroundStyle(AnimeColor.blue)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(AnimeColor.blue.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                Button {
                    cookieText = ""
                } label: {
                    Text(L("清空"))
                        .font(AnimeFont.fixed(size: 12.5))
                        .foregroundStyle(Color.primary.opacity(0.6))
                        .frame(width: 86, height: 42)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Button {
                loginWithCookie()
            } label: {
                HStack(spacing: 8) {
                    if loading { ProgressView().tint(.white) }
                    Text(loading ? L("正在登录…") : L("Cookie 登录"))
                        .font(AnimeFont.fixed(size: 15))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(AnimeColor.blue.opacity(loading ? 0.6 : 1), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(loading || cookieText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var phoneLoginForm: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "iphone")
                    .foregroundStyle(AnimeColor.blue)
                TextField(L("手机号"), text: $phone)
                    .keyboardType(.numberPad)
                    .textContentType(.telephoneNumber)
                    .font(AnimeFont.fixed(size: 14))
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 8) {
                Image(systemName: "lock")
                    .foregroundStyle(AnimeColor.blue)
                SecureField(L("密码"), text: $password)
                    .textContentType(.password)
                    .font(AnimeFont.fixed(size: 14))
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Button {
                loginPhone()
            } label: {
                HStack(spacing: 8) {
                    if loading { ProgressView().tint(.white) }
                    Text(loading ? L("正在登录…") : L("登录"))
                        .font(AnimeFont.fixed(size: 15))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(AnimeColor.blue.opacity(loading ? 0.6 : 1), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(loading || phone.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)

            Text(L("账号密码仅用于向网易云音乐接口登录，Cookie 只保存在本机；若触发安全验证请改用扫码登录。"))
                .font(AnimeFont.fixed(size: 11))
                .foregroundStyle(Color.primary.opacity(0.4))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var qrLoginPanel: some View {
        VStack(spacing: 12) {
            if let qrImage {
                Image(uiImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 230, height: 230)
                    .padding(14)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                ProgressView()
                    .frame(width: 230, height: 230)
            }
            Text(qrStatus)
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(Color.primary.opacity(0.8))
                .multilineTextAlignment(.center)
            Text(L("打开网易云音乐 App → 扫一扫 → 确认登录"))
                .font(AnimeFont.fixed(size: 11.5))
                .foregroundStyle(Color.primary.opacity(0.45))
                .multilineTextAlignment(.center)
            Button {
                startQR()
            } label: {
                Label(L("刷新二维码"), systemImage: "arrow.clockwise")
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(AnimeColor.blue)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onAppear {
            if qrImage == nil { startQR() }
        }
    }

    private func loginPhone() {
        let p = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        errorText = nil
        loading = true
        Task {
            do {
                try await session.loginCellphone(phone: p, password: password)
                await MainActor.run {
                    loading = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    loading = false
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func sendCaptchaCode() {
        let p = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !p.isEmpty else {
            errorText = L("请输入手机号")
            return
        }
        errorText = nil
        codeHint = nil
        sendingCode = true
        Task {
            do {
                try await session.sendCaptcha(phone: p)
                await MainActor.run {
                    sendingCode = false
                    codeHint = "\(L("验证码已发送至")) \(p)"
                    countdown = 60
                    countdownTask?.cancel()
                    countdownTask = Task {
                        for _ in 0..<60 {
                            if Task.isCancelled { return }
                            try? await Task.sleep(nanoseconds: 1_000_000_000)
                            if Task.isCancelled { return }
                            await MainActor.run {
                                countdown = max(0, countdown - 1)
                            }
                        }
                    }
                }
            } catch {
                await MainActor.run {
                    sendingCode = false
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func loginWithCaptcha() {
        let p = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = captcha.trimmingCharacters(in: .whitespacesAndNewlines)
        errorText = nil
        loading = true
        Task {
            do {
                try await session.loginCellphoneCaptcha(phone: p, captcha: c)
                await MainActor.run {
                    loading = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    loading = false
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func loginWithCookie() {
        let value = cookieText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            errorText = L("Cookie 中缺少 MUSIC_U")
            return
        }
        errorText = nil
        loading = true
        Task {
            do {
                try await session.loginWithCookie(value)
                await MainActor.run {
                    loading = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    loading = false
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func startQR() {
        qrTask?.cancel()
        errorText = nil
        qrImage = nil
        qrStatus = L("正在生成二维码…")
        qrTask = Task {
            do {
                let key = try await session.qrKey()
                let image = NeteaseSession.qrImage(from: "https://music.163.com/login?codekey=\(key)")
                await MainActor.run {
                    qrKey = key
                    qrImage = image
                    qrStatus = L("等待扫码…")
                }
                await pollQR(key: key)
            } catch {
                await MainActor.run {
                    errorText = error.localizedDescription
                    qrStatus = L("二维码生成失败")
                }
            }
        }
    }

    private func pollQR(key: String) async {
        for _ in 0..<150 {
            if Task.isCancelled { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if Task.isCancelled { return }
            do {
                let res = try await session.qrCheck(key: key)
                switch res.code {
                case 800:
                    await MainActor.run {
                        qrStatus = L("二维码已过期，请点击刷新")
                        qrImage = nil
                    }
                    return
                case 801:
                    await MainActor.run { qrStatus = L("等待扫码…") }
                case 802:
                    await MainActor.run { qrStatus = L("已扫码，请在手机上确认登录") }
                case 803:
                    await MainActor.run {
                        qrStatus = L("登录成功")
                        dismiss()
                    }
                    return
                case -462:
                    await MainActor.run {
                        qrStatus = L("网易云要求安全验证，请切换到「验证码」登录")
                        errorText = L("当前网络触发网易云安全验证，请改用验证码登录")
                        qrImage = nil
                    }
                    return
                default:
                    await MainActor.run {
                        qrStatus = res.message.isEmpty ? L("等待扫码…") : res.message
                    }
                }
            } catch {
                // 网络抖动时继续轮询
            }
        }
        await MainActor.run { qrStatus = L("二维码已失效，请刷新") }
    }
}

// MARK: - 封面 / 头像小图

struct NeteaseCoverView: View {
    let urlString: String
    let size: CGFloat
    var corner: CGFloat = 10

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.primary.opacity(0.07)
                Image(systemName: "music.note")
                    .font(AnimeFont.fixed(size: size * 0.32))
                    .foregroundStyle(Color.primary.opacity(0.28))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .task(id: urlString) {
            guard !urlString.isEmpty else { image = nil; return }
            if let cached = AnimeImageLoader.shared.cached(urlString) {
                image = cached
                return
            }
            image = await AnimeImageLoader.shared.load(urlString, maxPixel: max(size, 60) * 3)
        }
    }
}

struct NeteaseSquareCover: View {
    let urlString: String
    var corner: CGFloat = 12

    @State private var image: UIImage?

    var body: some View {
        Color.primary.opacity(0.07)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                ZStack {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "music.note")
                            .font(AnimeFont.fixed(size: 26))
                            .foregroundStyle(Color.primary.opacity(0.28))
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .task(id: urlString) {
                guard !urlString.isEmpty else { image = nil; return }
                if let cached = AnimeImageLoader.shared.cached(urlString) {
                    image = cached
                    return
                }
                image = await AnimeImageLoader.shared.load(urlString, maxPixel: 360)
            }
    }
}

struct NeteaseAvatarView: View {
    let urlString: String
    let size: CGFloat

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.primary.opacity(0.08)
                Image(systemName: "person.fill")
                    .font(AnimeFont.fixed(size: size * 0.45))
                    .foregroundStyle(Color.primary.opacity(0.4))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task(id: urlString) {
            guard !urlString.isEmpty else { image = nil; return }
            if let cached = AnimeImageLoader.shared.cached(urlString) {
                image = cached
                return
            }
            image = await AnimeImageLoader.shared.load(urlString, maxPixel: max(size, 40) * 3)
        }
    }
}
