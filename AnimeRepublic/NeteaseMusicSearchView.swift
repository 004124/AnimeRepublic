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
    @ObservedObject private var music = MusicPlayerViewModel.shared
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
    @State private var playlists: [NeteasePlaylist] = []
    @State private var playlistTotal = 0
    @State private var playlistOffset = 0
    @State private var albums: [NeteaseAlbum] = []
    @State private var albumTotal = 0
    @State private var albumOffset = 0
    @State private var mvs: [NeteaseMV] = []
    @State private var mvTotal = 0
    @State private var mvOffset = 0
    @State private var selectedPlaylist: NeteasePlaylist?
    @State private var selectedAlbum: NeteaseAlbum?
    @State private var mvRequest: PlayRequest?
    @State private var mvLoadingId: String?
    @State private var mvError: String?
    @State private var showNowPlaying = false

    private let pageSize = 30
    private enum MusicSearchKind { case songs, artists, playlists, albums, mvs }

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
        .fullScreenCover(item: $selectedArtist) { artist in
            NeteaseArtistDetailView(artist: artist)
                .environmentObject(library)
        }
        .fullScreenCover(item: $selectedPlaylist) { playlist in
            NeteasePlaylistSongsView(playlist: playlist)
                .environmentObject(library)
        }
        .fullScreenCover(item: $selectedAlbum) { album in
            NeteaseAlbumDetailView(album: album)
                .environmentObject(library)
        }
        .fullScreenCover(item: $mvRequest) { req in
            AnimePlayerView(request: req)
                .environmentObject(library)
        }
        .alert(L("提示"), isPresented: Binding(get: { mvError != nil }, set: { if !$0 { mvError = nil } })) {
            Button(L("知道了")) { mvError = nil }
        } message: {
            Text(mvError ?? "")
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
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                kindTab(title: L("歌曲"), count: total, kind: .songs)
                kindTab(title: L("歌手"), count: artistTotal, kind: .artists)
                kindTab(title: L("歌单"), count: playlistTotal, kind: .playlists)
                kindTab(title: L("专辑"), count: albumTotal, kind: .albums)
            }
            .padding(.horizontal, 4)
        }
        .frame(height: 42)
    }

    private func kindTab(title: String, count: Int, kind: MusicSearchKind) -> some View {
        let active = selectedKind == kind
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { selectedKind = kind }
        } label: {
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    Text(title)
                        .font(AnimeFont.fixed(size: 15))
                        .fontWeight(active ? .bold : .regular)
                    if count > 0 {
                        Text(formatCount(count))
                            .font(AnimeFont.fixed(size: 10.5))
                            .opacity(0.62)
                    }
                }
                .foregroundStyle(active ? Color.primary : Color.primary.opacity(0.45))
                Capsule()
                    .fill(active ? Color.primary : Color.clear)
                    .frame(width: 26, height: 2.5)
            }
            .frame(height: 38)
            .contentShape(Rectangle())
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
        switch selectedKind {
        case .songs:
            songsContent
        case .artists:
            artistsContent
        case .playlists:
            playlistsContent
        case .albums:
            albumsContent
        case .mvs:
            mvsContent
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
    private var playlistsContent: some View {
        if loading && playlists.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text(L("正在加载歌单…"))
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.5))
            }
            .padding(.top, 42)
        } else if playlists.isEmpty {
            Text(L("没有找到相关歌单"))
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(Color.primary.opacity(0.45))
                .padding(.top, 48)
        } else {
            VStack(spacing: 0) {
                ForEach(playlists) { item in
                    Button {
                        selectedPlaylist = item
                    } label: {
                        playlistRow(item)
                    }
                    .buttonStyle(.plain)
                    if item.id != playlists.last?.id {
                        Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 0.6).padding(.leading, 68)
                    }
                }
            }

            if loadingMore {
                ProgressView().padding(.vertical, 10)
            } else if playlists.count < playlistTotal {
                Button(L("加载更多")) { Task { await loadMorePlaylists() } }
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(AnimeColor.blue)
                    .padding(.vertical, 8)
                    .buttonStyle(.plain)
            } else {
                Text(String(format: L("共 %d 个歌单"), max(playlistTotal, playlists.count)))
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.38))
                    .padding(.vertical, 6)
            }
        }
    }

    private func playlistRow(_ item: NeteasePlaylist) -> some View {
        HStack(spacing: 12) {
            NeteaseCoverView(urlString: item.cover, size: 52, corner: 10)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(AnimeFont.fixed(size: 14.5))
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .lineLimit(2)
                Text(item.creator.isEmpty ? L("网易云音乐") : item.creator)
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.48))
                    .lineLimit(1)
                Text("\(item.trackCount) \(L("首歌曲"))" + (item.playCount > 0 ? " · \(formatCount(item.playCount)) \(L("次播放"))" : ""))
                    .font(AnimeFont.fixed(size: 10.5))
                    .foregroundStyle(Color.primary.opacity(0.38))
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(AnimeFont.fixed(size: 12))
                .foregroundStyle(Color.primary.opacity(0.28))
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var albumsContent: some View {
        if loading && albums.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text(L("正在加载专辑…"))
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.5))
            }
            .padding(.top, 42)
        } else if albums.isEmpty {
            Text(L("没有找到相关专辑"))
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(Color.primary.opacity(0.45))
                .padding(.top, 48)
        } else {
            VStack(spacing: 0) {
                ForEach(albums) { item in
                    Button {
                        selectedAlbum = item
                    } label: {
                        albumRow(item)
                    }
                    .buttonStyle(.plain)
                    if item.id != albums.last?.id {
                        Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 0.6).padding(.leading, 68)
                    }
                }
            }

            if loadingMore {
                ProgressView().padding(.vertical, 10)
            } else if albums.count < albumTotal {
                Button(L("加载更多")) { Task { await loadMoreAlbums() } }
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(AnimeColor.blue)
                    .padding(.vertical, 8)
                    .buttonStyle(.plain)
            } else {
                Text(String(format: L("共 %d 张专辑"), max(albumTotal, albums.count)))
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.38))
                    .padding(.vertical, 6)
            }
        }
    }

    private func albumRow(_ item: NeteaseAlbum) -> some View {
        HStack(spacing: 12) {
            NeteaseCoverView(urlString: item.pic, size: 52, corner: 10)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(AnimeFont.fixed(size: 14.5))
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .lineLimit(2)
                Text(item.artist.isEmpty ? L("未知歌手") : item.artist)
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.48))
                    .lineLimit(1)
                if item.songCount > 0 {
                    Text("\(item.songCount) \(L("首歌曲"))")
                        .font(AnimeFont.fixed(size: 10.5))
                        .foregroundStyle(Color.primary.opacity(0.38))
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(AnimeFont.fixed(size: 12))
                .foregroundStyle(Color.primary.opacity(0.28))
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var mvsContent: some View {
        if loading && mvs.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text(L("正在加载 MV…"))
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.5))
            }
            .padding(.top, 42)
        } else if mvs.isEmpty {
            Text(L("没有找到相关 MV"))
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(Color.primary.opacity(0.45))
                .padding(.top, 48)
        } else {
            VStack(spacing: 10) {
                ForEach(mvs) { mv in
                    Button {
                        Task { await playMV(mv) }
                    } label: {
                        mvRow(mv)
                    }
                    .buttonStyle(.plain)
                }
            }

            if loadingMore {
                ProgressView().padding(.vertical, 10)
            } else if mvs.count < mvTotal {
                Button(L("加载更多")) { Task { await loadMoreMVs() } }
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(AnimeColor.blue)
                    .padding(.vertical, 8)
                    .buttonStyle(.plain)
            } else {
                Text(String(format: L("共 %d 个 MV"), max(mvTotal, mvs.count)))
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.38))
                    .padding(.vertical, 6)
            }
        }
    }

    private func mvRow(_ mv: NeteaseMV) -> some View {
        HStack(spacing: 12) {
            ZStack {
                NeteaseMVThumb(urlString: mv.pic)
                if mvLoadingId == mv.id {
                    Color.black.opacity(0.42)
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "play.fill")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.42), in: Circle())
                }
            }
            .frame(width: 120, height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(mv.name)
                    .font(AnimeFont.fixed(size: 14.5))
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .lineLimit(2)
                Text(mv.artist.isEmpty ? L("未知歌手") : mv.artist)
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.52))
                    .lineLimit(1)
                Text("\(formatCount(mv.playCount)) \(L("次播放"))")
                    .font(AnimeFont.fixed(size: 10.5))
                    .foregroundStyle(Color.primary.opacity(0.38))
            }
            Spacer(minLength: 4)
        }
        .padding(10)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }

    private func playMV(_ mv: NeteaseMV) async {
        guard mvLoadingId == nil else { return }
        await MainActor.run { mvLoadingId = mv.id }
        do {
            let url = try await session.mvURL(id: mv.id)
            await MainActor.run {
                mvLoadingId = nil
                guard !url.isEmpty else {
                    mvError = L("获取播放地址失败")
                    return
                }
                let source = AnimeSource(id: "netease-mv-\(mv.id)",
                                         name: L("网易云音乐"),
                                         play: "netease-mv",
                                         quality: "",
                                         episodes: [mv.name],
                                         directURLs: [url])
                mvRequest = PlayRequest(animeId: "netease-mv-\(mv.id)",
                                        animeName: mv.name,
                                        pic: mv.pic,
                                        source: source,
                                        startIndex: 0,
                                        resumePosition: 0,
                                        saveHistory: false)
            }
        } catch {
            await MainActor.run {
                mvLoadingId = nil
                mvError = error.localizedDescription
            }
        }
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
            VStack(spacing: 0) {
                ForEach(songs) { song in
                    Button {
                        musicRequest = makeNeteaseMusicRequest(song)
                    } label: {
                        searchSongRow(song)
                    }
                    .buttonStyle(.plain)
                    if song.id != songs.last?.id {
                        Rectangle()
                            .fill(Color.primary.opacity(0.07))
                            .frame(height: 0.6)
                            .padding(.leading, 52)
                    }
                }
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

    private func searchSongRow(_ song: NeteaseSong) -> some View {
        HStack(spacing: 10) {
            NeteaseSquareCover(urlString: song.pic, corner: 8)
                .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(song.name)
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(Color.primary.opacity(0.92))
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
                    .foregroundStyle(Color.primary.opacity(0.48))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(durationString(song.duration))
                .font(AnimeFont.fixed(size: 10.5))
                .foregroundStyle(Color.primary.opacity(0.40))
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private func durationString(_ ms: Int) -> String {
        let total = max(0, ms) / 1000
        return String(format: "%d:%02d", total / 60, total % 60)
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
                playlists = []
                albums = []
                mvs = []
                offset = 0
                total = 0
                artistOffset = 0
                artistTotal = 0
                playlistOffset = 0
                playlistTotal = 0
                albumOffset = 0
                albumTotal = 0
                mvOffset = 0
                mvTotal = 0
                lastQuery = key
                hasSearched = true
            }
        }
        var songError: String?
        var artistError: String?
        var otherError: String?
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
        do {
            let res = try await session.searchPlaylists(keywords: key, limit: pageSize, offset: reset ? 0 : playlistOffset)
            await MainActor.run {
                if reset { playlists = res.playlists }
                else {
                    let existing = Set(playlists.map(\.id))
                    playlists.append(contentsOf: res.playlists.filter { !existing.contains($0.id) })
                }
                playlistOffset = playlists.count
                playlistTotal = res.total
            }
        } catch { otherError = error.localizedDescription }
        do {
            let res = try await session.searchAlbums(keywords: key, limit: pageSize, offset: reset ? 0 : albumOffset)
            await MainActor.run {
                if reset { albums = res.albums }
                else {
                    let existing = Set(albums.map(\.id))
                    albums.append(contentsOf: res.albums.filter { !existing.contains($0.id) })
                }
                albumOffset = albums.count
                albumTotal = res.total
            }
        } catch { otherError = error.localizedDescription }
        await MainActor.run {
            loading = false
            loadingMore = false
            if songs.isEmpty && artists.isEmpty && playlists.isEmpty && albums.isEmpty {
                errorText = songError ?? artistError ?? otherError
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

    private func loadMorePlaylists() async {
        guard !loadingMore, !loading, !lastQuery.isEmpty, playlists.count < playlistTotal else { return }
        await MainActor.run { loadingMore = true }
        do {
            let res = try await session.searchPlaylists(keywords: lastQuery, limit: pageSize, offset: playlists.count)
            await MainActor.run {
                let existing = Set(playlists.map(\.id))
                playlists.append(contentsOf: res.playlists.filter { !existing.contains($0.id) })
                playlistOffset = playlists.count
                playlistTotal = res.total
                loadingMore = false
                if res.playlists.isEmpty { playlistTotal = playlists.count }
            }
        } catch {
            await MainActor.run { loadingMore = false }
        }
    }

    private func loadMoreAlbums() async {
        guard !loadingMore, !loading, !lastQuery.isEmpty, albums.count < albumTotal else { return }
        await MainActor.run { loadingMore = true }
        do {
            let res = try await session.searchAlbums(keywords: lastQuery, limit: pageSize, offset: albums.count)
            await MainActor.run {
                let existing = Set(albums.map(\.id))
                albums.append(contentsOf: res.albums.filter { !existing.contains($0.id) })
                albumOffset = albums.count
                albumTotal = res.total
                loadingMore = false
                if res.albums.isEmpty { albumTotal = albums.count }
            }
        } catch {
            await MainActor.run { loadingMore = false }
        }
    }

    private func loadMoreMVs() async {
        guard !loadingMore, !loading, !lastQuery.isEmpty, mvs.count < mvTotal else { return }
        await MainActor.run { loadingMore = true }
        do {
            let res = try await session.searchMVs(keywords: lastQuery, limit: pageSize, offset: mvs.count)
            await MainActor.run {
                let existing = Set(mvs.map(\.id))
                mvs.append(contentsOf: res.mvs.filter { !existing.contains($0.id) })
                mvOffset = mvs.count
                mvTotal = res.total
                loadingMore = false
                if res.mvs.isEmpty { mvTotal = mvs.count }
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
        playlists = []
        albums = []
        mvs = []
        total = 0
        offset = 0
        artistTotal = 0
        artistOffset = 0
        playlistTotal = 0
        playlistOffset = 0
        albumTotal = 0
        albumOffset = 0
        mvTotal = 0
        mvOffset = 0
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

struct NeteaseMVThumb: View {
    let urlString: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.primary.opacity(0.08)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "play.rectangle")
                    .font(AnimeFont.fixed(size: 22))
                    .foregroundStyle(Color.primary.opacity(0.30))
            }
        }
        .task(id: urlString) {
            guard !urlString.isEmpty else { image = nil; return }
            if let cached = AnimeImageLoader.shared.cached(urlString) { image = cached; return }
            image = await AnimeImageLoader.shared.load(urlString, maxPixel: 360)
        }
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
                        musicTab
                            .padding(.top, 14)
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

    private var musicTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    playAll()
                } label: {
                    Image(systemName: "play.fill")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.black)
                        .frame(width: 42, height: 42)
                        .background(Color.white, in: Circle())
                        .shadow(color: Color.black.opacity(0.24), radius: 7, y: 3)
                }
                .buttonStyle(.plain)
                .disabled(displayedSongs.isEmpty)

                VStack(alignment: .leading, spacing: 3) {
                    Text(L("播放热门歌曲"))
                        .font(AnimeFont.fixed(size: 16))
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                    Text("\(displayedSongs.count) \(L("首歌曲")) · \(durationText)")
                        .font(AnimeFont.fixed(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.55))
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
                        .foregroundStyle(Color.white.opacity(0.78))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                Button {
                    sortDescending.toggle()
                } label: {
                    Image(systemName: sortDescending ? "arrow.up" : "arrow.down")
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 4)

            if loading && songs.isEmpty {
                VStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text(L("正在加载歌曲…"))
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else if let errorText, songs.isEmpty {
                VStack(spacing: 12) {
                    Text(errorText)
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(Color.white.opacity(0.65))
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
                    .foregroundStyle(Color.white.opacity(0.48))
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
                .foregroundStyle(Color.white.opacity(0.40))
                .frame(width: 20, alignment: .leading)

            NeteaseSquareCover(urlString: song.pic, corner: 8)
                .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(song.name)
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(Color.white.opacity(0.95))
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
                    .foregroundStyle(Color.white.opacity(0.48))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(durationString(song.duration))
                .font(AnimeFont.fixed(size: 10.5))
                .foregroundStyle(Color.white.opacity(0.40))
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

// MARK: - 歌手私信

struct ArtistMessageSheet: View {
    let artist: NeteaseArtist
    @Environment(\.dismiss) private var dismiss
    @State private var messages: [String] = []
    @State private var input = ""

    private var storageKey: String {
        "anime.netease.artistMessages.\(artist.id.isEmpty ? artist.name : artist.id)"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if messages.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(AnimeFont.fixed(size: 28))
                            .foregroundStyle(Color.primary.opacity(0.22))
                        Text(L("还没有私信记录"))
                            .font(AnimeFont.fixed(size: 13))
                            .foregroundStyle(Color.primary.opacity(0.45))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .trailing, spacing: 10) {
                            ForEach(Array(messages.enumerated()), id: \.offset) { _, msg in
                                Text(msg)
                                    .font(AnimeFont.fixed(size: 14))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(AnimeColor.blue, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .frame(maxWidth: 280, alignment: .trailing)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }

                HStack(spacing: 8) {
                    TextField(L("输入私信内容…"), text: $input)
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(Color.primary)
                        .padding(.horizontal, 12)
                        .frame(height: 42)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    Button {
                        send()
                    } label: {
                        Text(L("发送"))
                            .font(AnimeFont.fixed(size: 13))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .frame(height: 42)
                            .background(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray.opacity(0.5) : AnimeColor.blue, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
            }
            .navigationTitle("\(L("私信")) · \(artist.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("关闭")) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            messages = UserDefaults.standard.stringArray(forKey: storageKey) ?? []
        }
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        messages.append(text)
        UserDefaults.standard.set(messages, forKey: storageKey)
        input = ""
    }
}

// MARK: - 专辑详情（深色沉浸式）

struct NeteaseAlbumDetailView: View {
    let album: NeteaseAlbum

    @ObservedObject private var session = NeteaseSession.shared
    @ObservedObject private var music = MusicPlayerViewModel.shared
    @EnvironmentObject private var library: AnimeLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var detail: NeteaseAlbum?
    @State private var songs: [NeteaseSong] = []
    @State private var loading = true
    @State private var errorText: String?
    @State private var musicRequest: MusicPlayRequest?
    @State private var showNowPlaying = false
    @State private var bannerImage: UIImage?
    @State private var freeOnly = false
    @State private var sortDescending = false

    private var topSafeInset: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.top ?? 47
    }

    private var display: NeteaseAlbum { detail ?? album }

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

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Color.black.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        hero(width: geo.size.width, height: max(430, geo.size.height * 0.48))
                        songSection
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
                MusicMiniPlayerView(vm: music) { showNowPlaying = true }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.82).ignoresSafeArea(edges: .bottom))
            }
        }
        .preferredColorScheme(.dark)
        .environment(\.font, AnimeFont.fixed(size: 15))
        .task { await load() }
        .task(id: display.pic) {
            guard !display.pic.isEmpty else { bannerImage = nil; return }
            bannerImage = await AnimeImageLoader.shared.load(display.pic, maxPixel: 1200)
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

    private func hero(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            Color.black
            if let bannerImage {
                Image(uiImage: bannerImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
                    .opacity(0.92)
            }
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.16), location: 0.0),
                    .init(color: Color.black.opacity(0.36), location: 0.38),
                    .init(color: Color.black.opacity(0.82), location: 0.68),
                    .init(color: Color.black, location: 0.88),
                    .init(color: Color.black, location: 1.0)
                ],
                startPoint: .top, endPoint: .bottom
            )
            VStack(spacing: 10) {
                Text(display.name)
                    .font(AnimeFont.fixed(size: 26))
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.72)
                Text(display.artist.isEmpty ? L("未知歌手") : display.artist)
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(1)
                Text("\(songs.count) \(L("首歌曲")) · \(durationText)")
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.62))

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
                    .frame(height: 46)
                    .background(Color.white, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
                    .shadow(color: .black.opacity(songs.isEmpty ? 0 : 0.30), radius: 12, x: 0, y: 6)
                }
                .buttonStyle(.plain)
                .disabled(songs.isEmpty)
                .padding(.top, 2)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(width: width, height: height)
        .clipped()
    }

    private var topNav: some View {
        HStack {
            AnimeNavCircleButton(icon: "chevron.left", liquidGlass: true) { dismiss() }
            Spacer()
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 16)
        .padding(.top, topSafeInset + 6)
    }

    private var songSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("\(songs.count) \(L("首歌曲")) · \(durationText)")
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.55))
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
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 4)

            if loading && songs.isEmpty {
                VStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text(L("正在加载专辑详情…"))
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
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
                        .background(AnimeColor.blue, in: Capsule())
                        .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
            } else if songs.isEmpty {
                Text(L("暂无歌曲"))
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white.opacity(0.48))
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
                        if index < displayedSongs.count - 1 {
                            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.6).padding(.leading, 60)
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
                Text(song.name)
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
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
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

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
        do {
            let res = try await session.albumDetail(id: album.id)
            await MainActor.run {
                if !res.album.name.isEmpty { detail = res.album }
                songs = res.songs
                loading = false
            }
        } catch {
            await MainActor.run {
                errorText = error.localizedDescription
                loading = false
            }
        }
    }

    private func durationString(_ ms: Int) -> String {
        let total = max(0, ms) / 1000
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
