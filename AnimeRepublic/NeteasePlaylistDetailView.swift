import SwiftUI
import UIKit

// MARK: - 歌单详情（沉浸式拼贴封面 + 毛玻璃内容层）

struct NeteasePlaylistSongsView: View {
    let playlist: NeteasePlaylist

    @ObservedObject private var session = NeteaseSession.shared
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
    @State private var liked = true
    @State private var showShare = false
    @State private var sortDescending = false
    @State private var freeOnly = false
    @State private var showFilterMenu = false

    private let collageTile: CGFloat = 92

    private var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? (playlist.name.isEmpty ? L("我喜欢的音乐") : playlist.name) : t
    }

    private var displayCreator: String {
        let c = creator.trimmingCharacters(in: .whitespacesAndNewlines)
        if !c.isEmpty { return c }
        return playlist.creator.isEmpty ? L("网易云音乐") : playlist.creator
    }

    private var displayAvatar: String {
        if !creatorAvatar.isEmpty { return creatorAvatar }
        if creator.isEmpty || creator == session.profile?.nickname {
            return session.profile?.avatarUrl ?? ""
        }
        return ""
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

    private var collageCovers: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for url in songs.map(\.pic) + [playlist.cover] where !url.isEmpty {
            if seen.insert(url).inserted { list.append(url) }
        }
        if list.isEmpty { list = [""] }
        return list
    }

    var body: some View {
        ZStack(alignment: .top) {
            backgroundView
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer().frame(height: 172)
                    titleBlock
                    contentPanel
                        .padding(.horizontal, 14)
                        .padding(.top, 20)
                }
                .padding(.bottom, 34)
            }

            topNav
        }
        .background(Color(white: 0.055).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .environment(\.font, AnimeFont.fixed(size: 15))
        .task { await load() }
        .sheet(isPresented: $showShare) {
            ActivityView(items: ["\(displayTitle) - \(displayCreator)"])
        }
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environmentObject(library)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    // MARK: 背景拼贴

    private var backgroundView: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack {
                Color(white: 0.06)
                ZStack {
                    ForEach(0..<24, id: \.self) { i in
                        let row = i / 5
                        let col = i % 5
                        let covers = collageCovers
                        let url = covers[(row * 3 + col) % max(covers.count, 1)]
                        let rowShift: CGFloat = row % 2 == 0 ? 0 : -28
                        let x = CGFloat(col) * (collageTile - 14) - 64 + rowShift + CGFloat((i * 7) % 9)
                        let y = CGFloat(row) * (collageTile - 8) - 42 + CGFloat((i * 5) % 8)
                        let angle = Double((i % 5 - 2) * 3 + (row % 2 == 0 ? -5 : 5))
                        NeteaseSquareCover(urlString: url, corner: 5)
                            .frame(width: collageTile, height: collageTile)
                            .rotationEffect(.degrees(angle))
                            .position(x: x + collageTile / 2, y: y + collageTile / 2)
                    }
                }
                .frame(width: width, height: 500)
                .clipped()

                LinearGradient(stops: [
                    .init(color: Color.black.opacity(0.10), location: 0.0),
                    .init(color: Color(white: 0.06).opacity(0.34), location: 0.34),
                    .init(color: Color(white: 0.06).opacity(0.90), location: 0.62),
                    .init(color: Color(white: 0.055), location: 1.0)
                ], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: width, height: geo.size.height)
        }
    }

    // MARK: 顶部导航

    private var topNav: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(AnimeFont.fixed(size: 18))
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.black.opacity(0.18), in: Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showFilterMenu.toggle()
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(AnimeFont.fixed(size: 16))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.black.opacity(0.18), in: Circle())
            }
            .buttonStyle(.plain)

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
                    .frame(width: 38, height: 38)
                    .background(Color.black.opacity(0.18), in: Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: 标题区域

    private var titleBlock: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "heart.fill")
                    .font(AnimeFont.fixed(size: 18))
                    .foregroundStyle(.white)
                Text(displayTitle)
                    .font(AnimeFont.fixed(size: 27))
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22)

            HStack(spacing: 6) {
                NeteaseAvatarView(urlString: displayAvatar, size: 22)
                Text(displayCreator)
                    .font(AnimeFont.fixed(size: 12.5))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Image(systemName: "checkmark.seal.fill")
                    .font(AnimeFont.fixed(size: 11))
                    .foregroundStyle(Color(red: 0.32, green: 0.58, blue: 1.0))
                Text("·")
                    .font(AnimeFont.fixed(size: 12))
                    .foregroundStyle(.white.opacity(0.42))
                Text("\(formatCount(playCount)) \(L("次播放"))")
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.66))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 22)
        }
    }

    // MARK: 毛玻璃内容层

    private var contentPanel: some View {
        VStack(spacing: 16) {
            actionPills
            playControlRow
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 0.7)
                .padding(.horizontal, 2)
            songListSection
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 12)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color(white: 0.07).opacity(0.62))
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8)
            }
        }
    }

    private var actionPills: some View {
        HStack(spacing: 10) {
            actionPill(icon: "square.and.arrow.up", title: L("分享")) {
                showShare = true
            }
            actionPill(icon: "text.bubble", title: L("评论")) {
                showFilterMenu.toggle()
            }
            actionPill(icon: liked ? "heart.fill" : "heart", title: liked ? L("已收藏") : L("收藏")) {
                liked.toggle()
            }
        }
    }

    private func actionPill(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(AnimeFont.fixed(size: 13))
                Text(title)
                    .font(AnimeFont.fixed(size: 13))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(.ultraThinMaterial, in: Capsule())
            .background(Color.white.opacity(0.10), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }

    private var playControlRow: some View {
        HStack(spacing: 12) {
            Button {
                playAll()
            } label: {
                ZStack {
                    Circle()
                        .fill(.white)
                        .frame(width: 46, height: 46)
                    Image(systemName: "play.fill")
                        .font(AnimeFont.fixed(size: 16))
                        .foregroundStyle(.black)
                        .offset(x: 1)
                }
            }
            .buttonStyle(.plain)
            .disabled(songs.isEmpty)

            VStack(alignment: .leading, spacing: 3) {
                Text(L("播放全部"))
                    .font(AnimeFont.fixed(size: 15))
                    .foregroundStyle(.white)
                Text("\(songs.count) \(L("首歌曲")) · \(durationText)")
                    .font(AnimeFont.fixed(size: 11.5))
                    .foregroundStyle(.white.opacity(0.56))
            }

            Spacer(minLength: 6)

            HStack(spacing: 8) {
                Menu {
                    Button {
                        freeOnly = false
                    } label: {
                        Label(L("全部歌曲"), systemImage: freeOnly ? "" : "checkmark")
                    }
                    Button {
                        freeOnly = true
                    } label: {
                        Label(L("仅免费歌曲"), systemImage: freeOnly ? "checkmark" : "")
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.10), in: Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6))
                }

                Button {
                    sortDescending.toggle()
                } label: {
                    Image(systemName: sortDescending ? "arrow.up" : "arrow.down")
                        .font(AnimeFont.fixed(size: 15))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.10), in: Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: 歌曲列表

    @ViewBuilder
    private var songListSection: some View {
        if loading && songs.isEmpty {
            VStack(spacing: 10) {
                ProgressView().tint(.white)
                Text(L("正在加载歌曲…"))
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
                    .background(Color.white.opacity(0.14), in: Capsule())
                    .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
        } else if displayedSongs.isEmpty {
            Text(L("暂无歌曲"))
                .font(AnimeFont.fixed(size: 13))
                .foregroundStyle(.white.opacity(0.48))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(displayedSongs.enumerated()), id: \.element.id) { index, song in
                    Button {
                        play(startIndex: index)
                    } label: {
                        songRow(index: index, song: song)
                    }
                    .buttonStyle(.plain)

                    if index < displayedSongs.count - 1 {
                        Rectangle()
                            .fill(Color.white.opacity(0.07))
                            .frame(height: 0.6)
                            .padding(.leading, 62)
                    }
                }
            }
        }
    }

    private func songRow(index: Int, song: NeteaseSong) -> some View {
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(AnimeFont.fixed(size: 11.5))
                .foregroundStyle(.white.opacity(0.42))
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
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(durationString(song.duration))
                .font(AnimeFont.fixed(size: 10.5))
                .foregroundStyle(.white.opacity(0.42))

            Image(systemName: "ellipsis")
                .font(AnimeFont.fixed(size: 12))
                .foregroundStyle(.white.opacity(0.35))
                .frame(width: 18)
        }
        .padding(.vertical, 8)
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
        } catch {
            await MainActor.run {
                errorText = error.localizedDescription
                loading = false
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
