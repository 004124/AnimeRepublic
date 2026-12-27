import SwiftUI
import UIKit

// MARK: - 音乐页（网易云音乐在线搜索 / 试听 / 评论 / 账号登录）

struct AnimeMusicView: View {
    @ObservedObject private var session = NeteaseSession.shared
    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter

    @State private var keyword = ""
    @State private var lastQuery = ""
    @State private var songs: [NeteaseSong] = []
    @State private var total = 0
    @State private var offset = 0
    @State private var loading = false
    @State private var loadingMore = false
    @State private var errorText: String?
    @State private var hasSearched = false
    @State private var listTitle = ""
    @State private var selectedPlaylistID = ""

    @State private var recommendSongs: [NeteaseSong] = []
    @State private var loadingRecommend = false
    @State private var recommendError: String?

    @State private var playlists: [NeteasePlaylist] = []
    @State private var loadingPlaylists = false

    @State private var musicRequest: MusicPlayRequest?
    @State private var showLogin = false
    @State private var didLoad = false
    @State private var searchHistory: [String] = UserDefaults.standard.stringArray(forKey: "anime.netease.searchHistory") ?? []

    private let pageSize = 30
    private let songColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        header
                        searchBar
                        if !hasSearched && !searchHistory.isEmpty {
                            searchHistorySection
                        }
                        if session.isLoggedIn && !playlists.isEmpty && !hasSearched {
                            playlistSection
                        }
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
                .refreshable {
                    if hasSearched {
                        if !selectedPlaylistID.isEmpty {
                            await loadPlaylist(id: selectedPlaylistID, title: listTitle)
                        } else {
                            await performSearch(reset: true)
                        }
                    } else {
                        await loadRecommend()
                    }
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
                    await loadPlaylists()
                }
            }
        }
        .task(id: session.isLoggedIn) {
            guard didLoad else { return }
            if session.isLoggedIn {
                await session.refreshProfile()
                await loadPlaylists()
            } else {
                await MainActor.run { playlists = [] }
            }
        }
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environmentObject(library)
                .environment(\.layoutDirection, .leftToRight)
        }
        .sheet(isPresented: $showLogin) {
            NeteaseLoginSheet()
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("音乐"))
                    .font(AnimeFont.fixed(size: 26))
                    .foregroundStyle(Color.primary)
                Text(session.isLoggedIn ? "\(L("网易云音乐")) · \(session.profile?.nickname ?? L("已登录"))" : L("网易云音乐 · 在线搜索试听"))
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.48))
            }
            Spacer(minLength: 0)
            if session.isLoggedIn {
                Menu {
                    Button {
                        Task { await loadPlaylists() }
                    } label: {
                        Label(L("刷新我的歌单"), systemImage: "arrow.clockwise")
                    }
                    Button(role: .destructive) {
                        Task {
                            await session.logout()
                            toast.show(L("已退出网易云账号"))
                        }
                    } label: {
                        Label(L("退出登录"), systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } label: {
                    HStack(spacing: 6) {
                        NeteaseAvatarView(urlString: session.profile?.avatarUrl ?? "", size: 28)
                        Text(session.profile?.nickname ?? L("我的"))
                            .font(AnimeFont.fixed(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.86))
                            .lineLimit(1)
                            .frame(maxWidth: 90, alignment: .leading)
                        Image(systemName: "chevron.down")
                            .font(AnimeFont.fixed(size: 9))
                            .foregroundStyle(Color.primary.opacity(0.45))
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 36)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                }
            } else {
                Button {
                    showLogin = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "person.crop.circle")
                        Text(L("登录"))
                    }
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(AnimeColor.blue, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
    }

    // MARK: 搜索栏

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
                    resetToRecommend()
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

    // MARK: 我的歌单

    private var playlistSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(L("我的歌单"), systemImage: "music.note.list")
                    .font(AnimeFont.fixed(size: 14))
                    .foregroundStyle(Color.primary.opacity(0.9))
                Spacer()
                if loadingPlaylists { ProgressView() }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(playlists) { list in
                        Button {
                            Task { await loadPlaylist(id: list.id, title: list.name) }
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                NeteaseCoverView(urlString: list.cover, size: 108, corner: 12)
                                Text(list.name)
                                    .font(AnimeFont.fixed(size: 11.5))
                                    .foregroundStyle(Color.primary.opacity(0.85))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .frame(width: 108, alignment: .leading)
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
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }

    private var searchHistorySection: some View {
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

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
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
                Button(L("重试")) {
                    if hasSearched, !selectedPlaylistID.isEmpty {
                        Task { await loadPlaylist(id: selectedPlaylistID, title: listTitle) }
                    } else if hasSearched {
                        Task { await performSearch(reset: true) }
                    } else {
                        Task { await loadRecommend() }
                    }
                }
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 8)
                .background(AnimeColor.blue, in: Capsule())
                .buttonStyle(.plain)
            }
            .padding(.top, 42)
        } else if hasSearched {
            VStack(spacing: 10) {
                HStack {
                    Text(listTitle)
                        .font(AnimeFont.fixed(size: 14))
                        .foregroundStyle(Color.primary.opacity(0.9))
                        .lineLimit(1)
                    Spacer()
                    Button(L("返回推荐")) { resetToRecommend() }
                        .font(AnimeFont.fixed(size: 12))
                        .foregroundStyle(AnimeColor.blue)
                        .buttonStyle(.plain)
                }
                songList(songs)
                if loadingMore {
                    ProgressView().padding(.vertical, 10)
                } else if selectedPlaylistID.isEmpty && songs.count < total {
                    Button(L("加载更多")) { Task { await loadMore() } }
                        .font(AnimeFont.fixed(size: 13))
                        .foregroundStyle(AnimeColor.blue)
                        .padding(.vertical, 8)
                        .buttonStyle(.plain)
                } else if !songs.isEmpty {
                    Text(String(format: L("共 %d 首"), selectedPlaylistID.isEmpty ? max(total, songs.count) : songs.count))
                        .font(AnimeFont.fixed(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.38))
                        .padding(.vertical, 6)
                }
            }
        } else if loadingRecommend && recommendSongs.isEmpty {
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
                Text(L("输入歌名或歌手开始搜索"))
                    .font(AnimeFont.fixed(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.5))
                Text(L("支持在线试听、查看歌曲评论、登录后浏览我的歌单"))
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.35))
                    .multilineTextAlignment(.center)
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
                songList(recommendSongs)
            }
        }
    }

    private func songList(_ list: [NeteaseSong]) -> some View {
        LazyVGrid(columns: songColumns, spacing: 14) {
            ForEach(list) { song in
                songCard(song)
            }
        }
    }

    private func songCard(_ song: NeteaseSong) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Button {
                    play(song)
                } label: {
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

            }

            Button {
                play(song)
            } label: {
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

    // MARK: 数据操作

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
                selectedPlaylistID = ""
                listTitle = "\(L("搜索"))“\(key)”"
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
                if reset {
                    saveSearchHistory(key)
                }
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
        guard !loadingMore, !loading, !lastQuery.isEmpty, selectedPlaylistID.isEmpty, songs.count < total else { return }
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

    private func loadRecommend() async {
        await MainActor.run {
            loadingRecommend = true
            recommendError = nil
        }
        do {
            let list = try await session.recommendSongs(limit: 20)
            await MainActor.run {
                recommendSongs = list
                loadingRecommend = false
            }
        } catch {
            await MainActor.run {
                recommendError = error.localizedDescription
                loadingRecommend = false
            }
        }
    }

    private func loadPlaylists() async {
        guard let uid = session.profile?.userId, !uid.isEmpty else { return }
        await MainActor.run { loadingPlaylists = true }
        do {
            let list = try await session.userPlaylists(userId: uid)
            await MainActor.run {
                playlists = list
                loadingPlaylists = false
            }
        } catch {
            await MainActor.run { loadingPlaylists = false }
        }
    }

    private func loadPlaylist(id: String, title: String) async {
        await MainActor.run {
            loading = true
            errorText = nil
            songs = []
            total = 0
            offset = 0
            selectedPlaylistID = id
            listTitle = title
            hasSearched = true
        }
        do {
            let res = try await session.playlistSongs(id: id)
            await MainActor.run {
                songs = res.songs
                total = res.songs.count
                offset = res.songs.count
                if !res.name.isEmpty { listTitle = res.name }
                loading = false
            }
        } catch {
            await MainActor.run {
                errorText = error.localizedDescription
                loading = false
            }
        }
    }

    private func resetToRecommend() {
        keyword = ""
        songs = []
        total = 0
        offset = 0
        errorText = nil
        hasSearched = false
        selectedPlaylistID = ""
        listTitle = ""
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

    private func play(_ song: NeteaseSong) {
        let source = AnimeSource(id: "netease",
                                 name: L("网易云音乐"),
                                 play: "netease",
                                 quality: "",
                                 episodes: [song.displayTitle],
                                 directURLs: ["netease:\(song.id)"])
        musicRequest = MusicPlayRequest(animeId: "netease-\(song.id)",
                                        name: song.name,
                                        pic: song.pic,
                                        source: source,
                                        startIndex: 0,
                                        siteSubID: "",
                                        siteKey: "netease",
                                        siteName: L("网易云音乐"))
    }

    private func durationText(_ ms: Int) -> String {
        let total = max(0, ms / 1000)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - 评论弹层

struct NeteaseCommentsSheet: View {
    let song: NeteaseSong

    @Environment(\.dismiss) private var dismiss
    @State private var comments: [NeteaseComment] = []
    @State private var loading = true
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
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
                            ForEach(comments) { comment in
                                commentRow(comment)
                            }
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 30)
                }
                .refreshable { await load() }
            }
            .navigationTitle(L("歌曲评论"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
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

    private func commentRow(_ comment: NeteaseComment) -> some View {
        HStack(alignment: .top, spacing: 10) {
            NeteaseAvatarView(urlString: comment.avatar, size: 34)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(comment.nickname)
                        .font(AnimeFont.fixed(size: 12.5))
                        .foregroundStyle(Color.primary.opacity(0.86))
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
                    .font(AnimeFont.fixed(size: 13.5))
                    .foregroundStyle(Color.primary.opacity(0.82))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Text(dateText(comment.time))
                        .font(AnimeFont.fixed(size: 10.5))
                        .foregroundStyle(Color.primary.opacity(0.35))
                    if comment.likedCount > 0 {
                        Label("\(comment.likedCount)", systemImage: "hand.thumbsup")
                            .font(AnimeFont.fixed(size: 10.5))
                            .foregroundStyle(Color.primary.opacity(0.4))
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
        }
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
                        } else {
                            qrLoginPanel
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("关闭")) { dismiss() }
                        .font(AnimeFont.fixed(size: 14))
                }
            }
            .onChange(of: mode) { _, newValue in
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
