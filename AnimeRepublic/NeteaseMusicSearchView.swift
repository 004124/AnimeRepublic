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
                            siteName: L("网易云音乐"))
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
                            siteName: L("网易云音乐"))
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

    private let pageSize = 30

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
                offset = 0
                total = 0
                lastQuery = key
                hasSearched = true
            }
        }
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
                loading = false
                loadingMore = false
                if reset { saveSearchHistory(key) }
            }
        } catch {
            await MainActor.run {
                errorText = error.localizedDescription
                loading = false
                loadingMore = false
            }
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

    private func resetSearch() {
        keyword = ""
        lastQuery = ""
        songs = []
        total = 0
        offset = 0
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
}

// MARK: - 歌单歌曲页

struct NeteasePlaylistSongsView: View {
    let playlist: NeteasePlaylist

    @ObservedObject private var session = NeteaseSession.shared
    @EnvironmentObject private var library: AnimeLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var songs: [NeteaseSong] = []
    @State private var title: String = ""
    @State private var loading = true
    @State private var errorText: String?
    @State private var musicRequest: MusicPlayRequest?

    var body: some View {
        ZStack {
            AnimeBackground()
            VStack(spacing: 0) {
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
                    Text(title.isEmpty ? playlist.name : title)
                        .font(AnimeFont.fixed(size: 18))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Spacer()
                    Color.clear.frame(width: 40, height: 40)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 6)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        if loading {
                            VStack(spacing: 10) {
                                ProgressView()
                                Text(L("正在加载歌曲…"))
                                    .font(AnimeFont.fixed(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.5))
                            }
                            .padding(.top, 50)
                        } else if let errorText {
                            VStack(spacing: 12) {
                                Text(errorText)
                                    .font(AnimeFont.fixed(size: 13))
                                    .foregroundStyle(Color.primary.opacity(0.6))
                                    .multilineTextAlignment(.center)
                                Button(L("重试")) { Task { await load() } }
                                    .font(AnimeFont.fixed(size: 13))
                                    .foregroundStyle(AnimeColor.blue)
                                    .buttonStyle(.plain)
                            }
                            .padding(.top, 50)
                        } else if songs.isEmpty {
                            Text(L("暂无歌曲"))
                                .font(AnimeFont.fixed(size: 13))
                                .foregroundStyle(Color.primary.opacity(0.45))
                                .padding(.top, 50)
                        } else {
                            HStack(spacing: 10) {
                                Button {
                                    musicRequest = makeNeteaseMusicRequest(songs: songs, startIndex: 0)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "play.fill")
                                            .font(AnimeFont.fixed(size: 12))
                                        Text(L("播放全部"))
                                            .font(AnimeFont.fixed(size: 13))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 16)
                                    .frame(height: 36)
                                    .background(AnimeColor.blue, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                Spacer()
                                Text(String(format: L("%d 首"), songs.count))
                                    .font(AnimeFont.fixed(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                            }
                            NeteaseSongGrid(songs: songs) { song in
                                let idx = songs.firstIndex(where: { $0.id == song.id }) ?? 0
                                musicRequest = makeNeteaseMusicRequest(songs: songs, startIndex: idx)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
        }
        .environment(\.font, AnimeFont.fixed(size: 15))
        .task { await load() }
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environmentObject(library)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func load() async {
        await MainActor.run {
            loading = true
            errorText = nil
        }
        do {
            let res = try await session.playlistSongs(id: playlist.id)
            await MainActor.run {
                songs = res.songs
                if !res.name.isEmpty { title = res.name }
                loading = false
            }
        } catch {
            await MainActor.run {
                errorText = error.localizedDescription
                loading = false
            }
        }
    }
}
