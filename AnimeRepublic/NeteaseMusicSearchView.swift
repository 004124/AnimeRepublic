import SwiftUI
import UIKit

// MARK: - 网易云音乐：三列歌曲网格 / 独立搜索页 / 歌单歌曲页

func makeNeteaseMusicRequest(_ song: NeteaseSong) -> MusicPlayRequest {
    let source = AnimeSource(id: "netease",
                             name: L("网易云音乐"),
                             play: "netease",
                             quality: "",
                             episodes: [song.displayTitle],
                             directURLs: ["netease:\(song.id)"])
    return MusicPlayRequest(animeId: "netease-\(song.id)",
                            name: song.name,
                            pic: song.pic,
                            source: source,
                            startIndex: 0,
                            siteSubID: "",
                            siteKey: "netease",
                            siteName: L("网易云音乐"),
                            trackPics: [song.pic],
                            trackArtistIds: [song.artistId],
                            trackArtistNames: [song.artist])
}

func makeNeteaseMusicRequest(songs: [NeteaseSong], startIndex: Int = 0) -> MusicPlayRequest? {
    guard !songs.isEmpty else { return nil }
    let idx = min(max(startIndex, 0), songs.count - 1)
    let first = songs[idx]
    let source = AnimeSource(id: "netease",
                             name: L("网易云音乐"),
                             play: "netease",
                             quality: "",
                             episodes: songs.map { $0.displayTitle },
                             directURLs: songs.map { "netease:\($0.id)" })
    return MusicPlayRequest(animeId: "netease-\(first.id)",
                            name: first.name,
                            pic: first.pic,
                            source: source,
                            startIndex: idx,
                            siteSubID: "",
                            siteKey: "netease",
                            siteName: L("网易云音乐"),
                            trackPics: songs.map { $0.pic },
                            trackArtistIds: songs.map { $0.artistId },
                            trackArtistNames: songs.map { $0.artist })
}

struct NeteaseSongGrid: View {
    let songs: [NeteaseSong]
    let onPlay: (NeteaseSong) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(songs) { song in
                NeteaseSongCard(song: song) {
                    onPlay(song)
                }
            }
        }
    }
}

struct NeteaseSongCard: View {
    let song: NeteaseSong
    let onPlay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: onPlay) {
                NeteaseSquareCover(urlString: song.pic)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "play.fill")
                            .font(AnimeFont.fixed(size: 10))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Color.black.opacity(0.45), in: Circle())
                            .padding(6)
                    }
                    .overlay(alignment: .topLeading) {
                        if song.fee == 1 {
                            Text("VIP")
                                .font(AnimeFont.fixed(size: 9))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Color.orange.opacity(0.85), in: Capsule())
                                .padding(6)
                        }
                    }
            }
            .buttonStyle(.plain)

            Button(action: onPlay) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.name)
                        .font(AnimeFont.fixed(size: 12.5))
                        .foregroundStyle(Color.primary.opacity(0.92))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(song.artist.isEmpty ? L("未知歌手") : song.artist)
                        .font(AnimeFont.fixed(size: 10.5))
                        .foregroundStyle(Color.primary.opacity(0.5))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 独立音乐搜索页

struct NeteaseMusicSearchView: View {
    @ObservedObject private var session = NeteaseSession.shared
    @EnvironmentObject private var library: AnimeLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var keyword = ""
    @State private var lastQuery = ""
    @State private var songs: [NeteaseSong] = []
    @State private var total = 0
    @State private var offset = 0
    @State private var loading = false
    @State private var loadingMore = false
    @State private var errorText: String?
    @State private var hasSearched = false
    @State private var searchHistory: [String] = UserDefaults.standard.stringArray(forKey: "anime.netease.searchHistory") ?? []
    @State private var musicRequest: MusicPlayRequest?
    @State private var artists: [NeteaseArtist] = []
    @State private var artistTotal = 0
    @State private var artistOffset = 0
    @State private var selectedKind: MusicSearchKind = .songs
    @State private var selectedArtist: NeteaseArtist?

    private let pageSize = 30
    private enum MusicSearchKind { case artists, songs }

    var body: some View {
        ZStack {
            AnimeBackground()
            VStack(spacing: 0) {
                header
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        searchBar
                        if !hasSearched {
                            if !searchHistory.isEmpty {
                                historySection
                            }
                            VStack(spacing: 10) {
                                Image(systemName: "magnifyingglass")
                                    .font(AnimeFont.fixed(size: 30))
                                    .foregroundStyle(Color.primary.opacity(0.22))
                                Text(L("输入歌名或歌手开始搜索"))
                                    .font(AnimeFont.fixed(size: 13))
                                    .foregroundStyle(Color.primary.opacity(0.5))
                                Text(L("支持在线试听与查看歌曲评论"))
                                    .font(AnimeFont.fixed(size: 11))
                                    .foregroundStyle(Color.primary.opacity(0.35))
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.top, 50)
                        } else {
                            resultsHeader
                            kindTabs
                            resultsContent
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
        }
        .environment(\.font, AnimeFont.fixed(size: 15))
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environmentObject(library)
                .environment(\.layoutDirection, .leftToRight)
        }
        .fullScreenCover(item: $selectedArtist) { artist in
            NeteaseArtistDetailView(artist: artist)
                .environmentObject(library)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(AnimeFont.fixed(size: 17))
                    .foregroundStyle(Color.primary.opacity(0.86))
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            Text(L("搜索音乐"))
                .font(AnimeFont.fixed(size: 18))
                .foregroundStyle(Color.primary)
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(AnimeFont.fixed(size: 14))
                .foregroundStyle(AnimeColor.blue)
            TextField(L("搜索歌曲 / 歌手 / 专辑"), text: $keyword)
                .font(AnimeFont.fixed(size: 14))
                .foregroundStyle(Color.primary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { Task { await performSearch(reset: true) } }
            if !keyword.isEmpty {
                Button {
                    keyword = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.primary.opacity(0.3))
                }
                .buttonStyle(.plain)
            }
            Button {
                Task { await performSearch(reset: true) }
            } label: {
                Text(L("搜索"))
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(AnimeColor.blue, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(loading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(L("搜索历史"), systemImage: "clock.arrow.circlepath")
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(Color.primary.opacity(0.9))
                Spacer()
                Button(L("清除")) {
                    searchHistory = []
                    UserDefaults.standard.removeObject(forKey: "anime.netease.searchHistory")
                }
                .font(AnimeFont.fixed(size: 12))
                .foregroundStyle(AnimeColor.blue)
                .buttonStyle(.plain)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(searchHistory, id: \.self) { word in
                        Button {
                            keyword = word
                            Task { await performSearch(reset: true) }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "clock")
                                    .font(AnimeFont.fixed(size: 10))
                                Text(word)
                                    .font(AnimeFont.fixed(size: 12.5))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(Color.primary.opacity(0.75))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                removeSearchHistory(word)
                            } label: {
                                Label(L("删除"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }

    private var kindTabs: some View {
        HStack(spacing: 10) {
            kindTab(title: L("歌手"), count: artistTotal, kind: .artists)
            kindTab(title: L("歌曲"), count: total, kind: .songs)
            Spacer(minLength: 0)
        }
    }

    private func kindTab(title: String, count: Int, kind: MusicSearchKind) -> some View {
        let active = selectedKind == kind
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { selectedKind = kind }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(AnimeFont.fixed(size: 14))
                if count > 0 {
                    Text(formatCount(count))
                        .font(AnimeFont.fixed(size: 10.5))
                        .opacity(0.72)
                }
            }
            .foregroundStyle(active ? Color.white : Color.primary.opacity(0.68))
            .padding(.horizontal, 16)
            .frame(height: 34)
            .background(active ? AnimeColor.blue : Color.primary.opacity(0.06), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var resultsHeader: some View {
        HStack {
            Text("\(L("搜索"))“\(lastQuery)”")
                .font(AnimeFont.fixed(size: 14))
                .foregroundStyle(Color.primary.opacity(0.9))
                .lineLimit(1)
            Spacer()
            Button(L("清除")) {
                resetSearch()
            }
            .font(AnimeFont.fixed(size: 12))
            .foregroundStyle(AnimeColor.blue)
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        if selectedKind == .artists {
            artistsContent
        } else {
            songsContent
        }
    }

    @ViewBuilder
    private var artistsContent: some View {
        if loading && artists.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text(L("正在加载歌手…"))
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.5))
            }
            .padding(.top, 42)
        } else if let errorText, artists.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(AnimeFont.fixed(size: 28))
                    .foregroundStyle(AnimeColor.orange)
                Text(errorText)
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.62))
                    .multilineTextAlignment(.center)
                Button(L("重试")) { Task { await performSearch(reset: true) } }
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 8)
                    .background(AnimeColor.blue, in: Capsule())
                    .buttonStyle(.plain)
            }
            .padding(.top, 42)
        } else if artists.isEmpty {
            Text(L("没有找到相关歌手"))
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(Color.primary.opacity(0.45))
                .padding(.top, 48)
        } else {
            VStack(spacing: 0) {
                ForEach(artists) { artist in
                    Button {
                        selectedArtist = artist
                    } label: {
                        artistRow(artist)
                    }
                    .buttonStyle(.plain)
                    if artist.id != artists.last?.id {
                        Rectangle()
                            .fill(Color.primary.opacity(0.07))
                            .frame(height: 0.6)
                            .padding(.leading, 68)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            if loadingMore {
                ProgressView().padding(.vertical, 10)
            } else if artists.count < artistTotal {
                Button(L("加载更多")) { Task { await loadMoreArtists() } }
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(AnimeColor.blue)
                    .padding(.vertical, 8)
                    .buttonStyle(.plain)
            } else {
                Text(String(format: L("共 %d 位歌手"), max(artistTotal, artists.count)))
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.38))
                    .padding(.vertical, 6)
            }
        }
    }

    private func artistRow(_ artist: NeteaseArtist) -> some View {
        HStack(spacing: 12) {
            NeteaseAvatarView(urlString: artist.pic, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(artist.name)
                    .font(AnimeFont.fixed(size: 15))
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .lineLimit(1)
                if !artist.alias.isEmpty {
                    Text(artist.alias)
                        .font(AnimeFont.fixed(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.48))
                        .lineLimit(1)
                }
                if artist.fansCount > 0 {
                    Text("\(L("粉丝")) \(formatCount(artist.fansCount))")
                        .font(AnimeFont.fixed(size: 10.5))
                        .foregroundStyle(Color.primary.opacity(0.38))
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(AnimeFont.fixed(size: 12))
                .foregroundStyle(Color.primary.opacity(0.28))
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var songsContent: some View {
        if loading && songs.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text(L("正在加载歌曲…"))
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.5))
            }
            .padding(.top, 42)
        } else if let errorText, songs.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(AnimeFont.fixed(size: 28))
                    .foregroundStyle(AnimeColor.orange)
                Text(errorText)
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.62))
                    .multilineTextAlignment(.center)
                Button(L("重试")) { Task { await performSearch(reset: true) } }
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 8)
                    .background(AnimeColor.blue, in: Capsule())
                    .buttonStyle(.plain)
            }
            .padding(.top, 42)
        } else if songs.isEmpty {
            Text(L("没有找到相关歌曲"))
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(Color.primary.opacity(0.45))
                .padding(.top, 48)
        } else {
            NeteaseSongGrid(songs: songs) { song in
                musicRequest = makeNeteaseMusicRequest(song)
            }
            if loadingMore {
                ProgressView().padding(.vertical, 10)
            } else if songs.count < total {
                Button(L("加载更多")) { Task { await loadMore() } }
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(AnimeColor.blue)
                    .padding(.vertical, 8)
                    .buttonStyle(.plain)
            } else {
                Text(String(format: L("共 %d 首"), max(total, songs.count)))
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.38))
                    .padding(.vertical, 6)
            }
        }
    }

    private func performSearch(reset: Bool) async {
        let key = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        await MainActor.run {
            loading = true
            errorText = nil
            if reset {
                songs = []
                artists = []
                offset = 0
                total = 0
                artistOffset = 0
                artistTotal = 0
                lastQuery = key
                hasSearched = true
            }
        }
        var songError: String?
        var artistError: String?
        do {
            let res = try await session.search(keywords: key, limit: pageSize, offset: reset ? 0 : offset)
            await MainActor.run {
                if reset {
                    songs = res.songs
                } else {
                    let existing = Set(songs.map(\.id))
                    songs.append(contentsOf: res.songs.filter { !existing.contains($0.id) })
                }
                offset = songs.count
                total = res.total
            }
        } catch {
            songError = error.localizedDescription
        }
        do {
            let res = try await session.searchArtists(keywords: key, limit: pageSize, offset: reset ? 0 : artistOffset)
            await MainActor.run {
                if reset {
                    artists = res.artists
                } else {
                    let existing = Set(artists.map(\.id))
                    artists.append(contentsOf: res.artists.filter { !existing.contains($0.id) })
                }
                artistOffset = artists.count
                artistTotal = res.total
            }
        } catch {
            artistError = error.localizedDescription
        }
        await MainActor.run {
            loading = false
            loadingMore = false
            if songs.isEmpty && artists.isEmpty {
                errorText = songError ?? artistError
            }
            if reset { saveSearchHistory(key) }
        }
    }

    private func loadMore() async {
        guard !loadingMore, !loading, !lastQuery.isEmpty, songs.count < total else { return }
        await MainActor.run { loadingMore = true }
        do {
            let res = try await session.search(keywords: lastQuery, limit: pageSize, offset: songs.count)
            await MainActor.run {
                let existing = Set(songs.map(\.id))
                songs.append(contentsOf: res.songs.filter { !existing.contains($0.id) })
                offset = songs.count
                total = res.total
                loadingMore = false
                if res.songs.isEmpty { total = songs.count }
            }
        } catch {
            await MainActor.run { loadingMore = false }
        }
    }

    private func loadMoreArtists() async {
        guard !loadingMore, !loading, !lastQuery.isEmpty, artists.count < artistTotal else { return }
        await MainActor.run { loadingMore = true }
        do {
            let res = try await session.searchArtists(keywords: lastQuery, limit: pageSize, offset: artists.count)
            await MainActor.run {
                let existing = Set(artists.map(\.id))
                artists.append(contentsOf: res.artists.filter { !existing.contains($0.id) })
                artistOffset = artists.count
                artistTotal = res.total
                loadingMore = false
                if res.artists.isEmpty { artistTotal = artists.count }
            }
        } catch {
            await MainActor.run { loadingMore = false }
        }
    }

    private func resetSearch() {
        keyword = ""
        lastQuery = ""
        songs = []
        artists = []
        total = 0
        offset = 0
        artistTotal = 0
        artistOffset = 0
        errorText = nil
        hasSearched = false
        loading = false
        loadingMore = false
    }

    private func saveSearchHistory(_ word: String) {
        let key = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        var list = searchHistory.filter { $0 != key }
        list.insert(key, at: 0)
        if list.count > 20 { list = Array(list.prefix(20)) }
        searchHistory = list
        UserDefaults.standard.set(list, forKey: "anime.netease.searchHistory")
    }

    private func removeSearchHistory(_ word: String) {
        searchHistory.removeAll { $0 == word }
        UserDefaults.standard.set(searchHistory, forKey: "anime.netease.searchHistory")
    }

    private func formatCount(_ value: Int) -> String {
        if value >= 100000000 { return String(format: "%.1f亿", Double(value) / 100000000.0) }
        if value >= 10000 { return String(format: "%.1f万", Double(value) / 10000.0) }
        return "\(value)"
    }
}

// MARK: - 歌曲收藏（本地持久化）

final class NeteaseSongFavorites: ObservableObject {
    static let shared = NeteaseSongFavorites()
    private let key = "anime.netease.favoriteSongs"
    @Published private(set) var ids: Set<String>

    private init() {
        let list = UserDefaults.standard.stringArray(forKey: key) ?? []
        ids = Set(list)
    }

    func isFavorite(_ id: String) -> Bool { ids.contains(id) }

    func toggle(_ id: String) {
        guard !id.isEmpty else { return }
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
        UserDefaults.standard.set(Array(ids), forKey: key)
    }
}

// MARK: - 歌手详情（深色沉浸式头部 + 浅色圆角内容区）

struct NeteaseArtistDetailView: View {
    let artist: NeteaseArtist

    @ObservedObject private var session = NeteaseSession.shared
    @ObservedObject private var music = MusicPlayerViewModel.shared
    @ObservedObject private var songFav = NeteaseSongFavorites.shared
    @EnvironmentObject private var library: AnimeLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var detail: NeteaseArtist?
    @State private var songs: [NeteaseSong] = []
    @State private var loading = true
    @State private var errorText: String?
    @State private var selectedTab = 0
    @State private var followed = false
    @State private var musicRequest: MusicPlayRequest?
    @State private var showNowPlaying = false
    @State private var bannerImage: UIImage?
    @State private var freeOnly = false
    @State private var sortDescending = false
    @State private var tipText: String?

    private var topSafeInset: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.top ?? 47
    }

    private var display: NeteaseArtist { detail ?? artist }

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
        if minutes >= 60 { return "\(minutes / 60) \(L("小时")) \(minutes % 60) \(L("分钟"))" }
        return "\(max(1, minutes)) \(L("分钟"))"
    }

    private var favoriteCount: Int {
        songs.filter { songFav.isFavorite($0.id) }.count
    }

    private var onlineCount: Int {
        if display.onlineCount > 0 { return display.onlineCount }
        if let play = songs.first?.playCount, play > 0 { return max(1, play / 100) }
        return max(1, display.fansCount / 24)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Color.black.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        heroSection(width: geo.size.width, height: max(560, geo.size.height * 0.62))
                        contentPanel
                            .padding(.bottom, music.hasSession ? 96 : 40)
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
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.82).ignoresSafeArea(edges: .bottom))
            }
        }
        .overlay(alignment: .top) {
            if let tipText {
                Text(tipText)
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.black.opacity(0.78), in: Capsule())
                    .padding(.top, topSafeInset + 56)
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .environment(\.font, AnimeFont.fixed(size: 15))
        .task { await load() }
        .task(id: display.pic) {
            guard !display.pic.isEmpty else { bannerImage = nil; return }
            bannerImage = await AnimeImageLoader.shared.load(display.pic, maxPixel: 1400)
        }
        .onAppear {
            let list = UserDefaults.standard.stringArray(forKey: "anime.netease.followedArtists") ?? []
            followed = list.contains(artist.id)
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

    // MARK: 顶部沉浸背景

    private func heroSection(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            Color.black
            if let bannerImage {
                Image(uiImage: bannerImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
                    .overlay(Color.black.opacity(0.18))
            } else if !display.pic.isEmpty {
                NeteaseAvatarView(urlString: display.pic, size: min(width, height))
                    .frame(width: width, height: height)
                    .clipped()
                    .blur(radius: 2)
            }
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.12), location: 0.0),
                    .init(color: Color.black.opacity(0.28), location: 0.36),
                    .init(color: Color.black.opacity(0.76), location: 0.62),
                    .init(color: Color.black, location: 0.86),
                    .init(color: Color.black, location: 1.0)
                ],
                startPoint: .top, endPoint: .bottom
            )
            .allowsHitTesting(false)

            VStack(spacing: 10) {
                NeteaseAvatarView(urlString: display.pic, size: 118)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.88), lineWidth: 2))
                    .shadow(color: .black.opacity(0.45), radius: 16, y: 6)

                Text(display.name)
                    .font(AnimeFont.fixed(size: 25))
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if !display.alias.isEmpty {
                    Text(display.alias)
                        .font(AnimeFont.fixed(size: 12.5))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }

                HStack(spacing: 0) {
                    statColumn(value: formatCount(display.fansCount), title: L("粉丝"))
                    Rectangle().fill(Color.white.opacity(0.16)).frame(width: 1, height: 24)
                    statColumn(value: formatCount(onlineCount), title: L("在线收听"))
                }
                .padding(.top, 2)

                HStack(spacing: 10) {
                    Button {
                        toggleFollow()
                    } label: {
                        Text(followed ? L("已关注") : L("关注"))
                            .font(AnimeFont.fixed(size: 14))
                            .fontWeight(.semibold)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(followed ? Color(red: 0.42, green: 0.42, blue: 0.46) : Color(red: 0.96, green: 0.20, blue: 0.28), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        showTip(L("感谢支持"))
                    } label: {
                        Text(L("支持"))
                            .font(AnimeFont.fixed(size: 14))
                            .fontWeight(.semibold)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(Color(red: 0.21, green: 0.21, blue: 0.24), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)

                Button {
                    for song in songs { songFav.toggle(song.id) }
                    let nowCount = songs.filter { songFav.isFavorite($0.id) }.count
                    showTip(nowCount > 0 ? String(format: L("已收藏 %d 首歌曲"), nowCount) : L("已取消收藏全部歌曲"))
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: favoriteCount > 0 ? "heart.fill" : "heart")
                            .font(AnimeFont.fixed(size: 15))
                            .foregroundStyle(favoriteCount > 0 ? AnimeColor.pink : Color.white.opacity(0.88))
                        Text(String(format: L("已收藏 %d 首歌曲"), favoriteCount))
                            .font(AnimeFont.fixed(size: 13))
                            .foregroundStyle(.white.opacity(0.92))
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(AnimeFont.fixed(size: 11))
                            .foregroundStyle(.white.opacity(0.35))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(width: width, height: height)
        .clipped()
    }

    private func statColumn(value: String, title: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(AnimeFont.fixed(size: 15))
                .fontWeight(.bold)
                .foregroundStyle(.white)
            Text(title)
                .font(AnimeFont.fixed(size: 10.5))
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
    }

    private var topNav: some View {
        HStack {
            AnimeNavCircleButton(icon: "chevron.left", liquidGlass: true) {
                dismiss()
            }
            Spacer()
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 16)
        .padding(.top, topSafeInset + 6)
    }

    // MARK: 白色内容面板

    private var contentPanel: some View {
        VStack(spacing: 0) {
            tabBar
            if selectedTab == 0 {
                musicTab
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "music.note.list")
                        .font(AnimeFont.fixed(size: 26))
                        .foregroundStyle(Color.black.opacity(0.18))
                    Text(L("暂无内容"))
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(Color.black.opacity(0.42))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 56)
            }
        }
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private var tabBar: some View {
        let tabs = [L("音乐"), L("专辑"), L("活动"), L("乐迷"), L("周边")]
        return HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { idx in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { selectedTab = idx }
                } label: {
                    VStack(spacing: 6) {
                        Text(tabs[idx])
                            .font(AnimeFont.fixed(size: 15))
                            .fontWeight(selectedTab == idx ? .bold : .regular)
                            .foregroundStyle(selectedTab == idx ? Color.black : Color.black.opacity(0.42))
                        Capsule()
                            .fill(selectedTab == idx ? Color.black : Color.clear)
                            .frame(width: 20, height: 3)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    private var musicTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    playAll()
                } label: {
                    Image(systemName: "play.fill")
                        .font(AnimeFont.fixed(size: 19))
                        .foregroundStyle(.white)
                        .frame(width: 50, height: 50)
                        .background(AnimeColor.blue, in: Circle())
                        .shadow(color: AnimeColor.blue.opacity(0.28), radius: 8, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(displayedSongs.isEmpty)

                VStack(alignment: .leading, spacing: 3) {
                    Text(L("播放热门歌曲"))
                        .font(AnimeFont.fixed(size: 16))
                        .fontWeight(.bold)
                        .foregroundStyle(.black)
                    Text("\(displayedSongs.count) \(L("首歌曲")) · \(durationText)")
                        .font(AnimeFont.fixed(size: 11.5))
                        .foregroundStyle(Color.black.opacity(0.48))
                }
                Spacer(minLength: 0)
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
                        .foregroundStyle(Color.black.opacity(0.62))
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.06), in: Circle())
                }
                Button {
                    sortDescending.toggle()
                } label: {
                    Image(systemName: sortDescending ? "arrow.up" : "arrow.down")
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(Color.black.opacity(0.62))
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 4)

            if loading && songs.isEmpty {
                VStack(spacing: 10) {
                    ProgressView().tint(.black.opacity(0.55))
                    Text(L("正在加载歌曲…"))
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(Color.black.opacity(0.48))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else if let errorText, songs.isEmpty {
                VStack(spacing: 12) {
                    Text(errorText)
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(Color.black.opacity(0.55))
                        .multilineTextAlignment(.center)
                    Button(L("重试")) { Task { await load() } }
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 8)
                        .background(AnimeColor.blue, in: Capsule())
                        .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else if displayedSongs.isEmpty {
                Text(L("暂无歌曲"))
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(Color.black.opacity(0.42))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(displayedSongs.enumerated()), id: \.element.id) { index, song in
                        Button {
                            play(startIndex: index)
                        } label: {
                            songRow(index: index, song: song)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                songFav.toggle(song.id)
                            } label: {
                                Label(songFav.isFavorite(song.id) ? L("取消收藏") : L("收藏"), systemImage: songFav.isFavorite(song.id) ? "heart.slash" : "heart")
                            }
                        }
                        if index < displayedSongs.count - 1 {
                            Rectangle()
                                .fill(Color.black.opacity(0.06))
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
                .foregroundStyle(Color.black.opacity(0.34))
                .frame(width: 20, alignment: .leading)

            NeteaseSquareCover(urlString: song.pic, corner: 8)
                .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(song.name)
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(Color.black.opacity(0.88))
                        .lineLimit(1)
                    if song.fee == 1 {
                        Text("VIP")
                            .font(AnimeFont.fixed(size: 8))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.86), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                    }
                }
                Text(song.artist.isEmpty ? L("未知歌手") : song.artist)
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color.black.opacity(0.42))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(durationString(song.duration))
                .font(AnimeFont.fixed(size: 10.5))
                .foregroundStyle(Color.black.opacity(0.34))
        }
        .padding(.horizontal, 16)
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

    private func toggleFollow() {
        var list = UserDefaults.standard.stringArray(forKey: "anime.netease.followedArtists") ?? []
        if followed {
            list.removeAll { $0 == artist.id }
        } else if !list.contains(artist.id) {
            list.append(artist.id)
        }
        UserDefaults.standard.set(list, forKey: "anime.netease.followedArtists")
        followed.toggle()
        showTip(followed ? L("已关注") : L("已取消关注"))
    }

    private func showTip(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { tipText = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation(.easeIn(duration: 0.18)) {
                if tipText == text { tipText = nil }
            }
        }
    }

    private func load() async {
        await MainActor.run {
            loading = true
            errorText = nil
        }
        var target = artist
        if target.id.isEmpty, !target.name.isEmpty {
            if let res = try? await session.searchArtists(keywords: target.name, limit: 1),
               let found = res.artists.first {
                target = found
            }
        }
        guard !target.id.isEmpty else {
            await MainActor.run {
                errorText = L("获取歌手详情失败")
                loading = false
            }
            return
        }
        var merged = target
        if let d = try? await session.artistDetail(id: target.id) {
            merged.name = d.name.isEmpty ? merged.name : d.name
            if !d.alias.isEmpty { merged.alias = d.alias }
            if !d.pic.isEmpty { merged.pic = d.pic }
            if d.fansCount > 0 { merged.fansCount = d.fansCount }
            if d.onlineCount > 0 { merged.onlineCount = d.onlineCount }
            if !d.briefDesc.isEmpty { merged.briefDesc = d.briefDesc }
            if d.musicSize > 0 { merged.musicSize = d.musicSize }
            if d.albumSize > 0 { merged.albumSize = d.albumSize }
        }
        do {
            let hot = try await session.artistHotSongs(id: target.id, limit: 50)
            await MainActor.run {
                detail = merged
                songs = hot
                loading = false
            }
            await prefetchCovers(hot)
        } catch {
            await MainActor.run {
                detail = merged
                errorText = error.localizedDescription
                loading = false
            }
        }
    }

    private func prefetchCovers(_ list: [NeteaseSong]) async {
        await withTaskGroup(of: Void.self) { group in
            for song in list.prefix(12) where !song.pic.isEmpty {
                group.addTask { _ = await AnimeImageLoader.shared.load(song.pic, maxPixel: 360) }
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
