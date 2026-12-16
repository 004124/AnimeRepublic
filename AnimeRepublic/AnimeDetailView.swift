import SwiftUI

struct AnimeDetailView: View {
    let item: AnimeItem
    var autoResume: Bool = false

    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @Environment(\.dismiss) private var dismiss

    @State private var detail: AnimeDetail?
    @State private var sources: [AnimeSource] = []
    @State private var sourceIndex = 0
    @State private var loading = true
    @State private var buildingSources = false
    @State private var errorText: String?
    @State private var expanded = false
    @State private var playRequest: PlayRequest?
    @State private var didAutoResume = false

    private let epColumns = [GridItem(.adaptive(minimum: 78), spacing: 8)]

    private var isFav: Bool { library.isFavorite(item.id) }
    private var history: WatchRecord? { library.record(for: item.id) }
    private var currentSource: AnimeSource? {
        sources.indices.contains(sourceIndex) ? sources[sourceIndex] : nil
    }

    var body: some View {
        ZStack {
            detailBackground
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 14) {
                    if loading && detail == nil {
                        VStack(spacing: 12) {
                            ProgressView()
                            Text("正在加载详情…")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.45))
                        }
                        .padding(.top, 90)
                    } else if let errorText, detail == nil {
                        VStack(spacing: 12) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(AnimeColor.orange)
                            Text(errorText)
                                .font(.system(size: 13))
                                .foregroundStyle(Color.primary.opacity(0.6))
                                .multilineTextAlignment(.center)
                            AnimeMainButton(title: "重试", icon: "arrow.clockwise") {
                                Task { await load() }
                            }
                            .frame(width: 130)
                        }
                        .padding(.top, 80)
                    } else if let detail {
                        headerCard(detail)
                        actionRow(detail)
                        sourceSection
                        episodeSection
                        synopsisCard(detail)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 50)
            }
        }
        .navigationTitle(detail?.name ?? item.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.primary)
                        .frame(width: 36, height: 36)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay {
                            Circle().strokeBorder(
                                LinearGradient(colors: [Color.white.opacity(0.75), Color.white.opacity(0.12)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 0.9)
                        }
                        .overlay(alignment: .top) {
                            Circle()
                                .strokeBorder(Color.white.opacity(0.5), lineWidth: 0.5)
                                .blur(radius: 0.6)
                                .padding(1)
                        }
                        .shadow(color: Color.black.opacity(0.18), radius: 8, x: 0, y: 4)
                }
                .buttonStyle(.plain)
            }
        }
        .fullScreenCover(item: $playRequest) { req in
            AnimePlayerView(request: req)
                .environmentObject(library)
        }
        .task {
            if detail == nil { await load() }
        }
    }

    // MARK: 海报模糊背景

    @ViewBuilder
    private var detailBackground: some View {
        let poster = detail?.pic ?? item.pic
        if !poster.isEmpty {
            BlurredPosterBackground(urlString: poster)
        } else {
            AnimeBackground()
        }
    }

    // MARK: 头部卡片

    private func headerCard(_ d: AnimeDetail) -> some View {
        HStack(alignment: .top, spacing: 14) {
            AnimeImage(urlString: d.pic.isEmpty ? item.pic : d.pic, corner: 14)
                .frame(width: 108, height: 150)
                .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)

            VStack(alignment: .leading, spacing: 8) {
                Text(d.name)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(3)

                HStack(spacing: 6) {
                    if !d.year.isEmpty { AnimeTag(text: d.year, color: AnimeColor.purple) }
                    if !d.area.isEmpty { AnimeTag(text: d.area, color: AnimeColor.green) }
                    if !d.remark.isEmpty { AnimeTag(text: d.remark, color: AnimeColor.orange) }
                }

                if !d.director.isEmpty {
                    Text("导演：\(d.director)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.primary.opacity(0.5))
                        .lineLimit(1)
                }
                if !d.actor.isEmpty {
                    Text("声优：\(d.actor)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.primary.opacity(0.5))
                        .lineLimit(2)
                }
                if let rec = history {
                    Text("看到 \(episodeName(rec.episode)) · \(rec.residualText)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(AnimeColor.blue)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .animeGlassCard(padding: 12, corner: 20)
    }

    private func actionRow(_ d: AnimeDetail) -> some View {
        HStack(spacing: 10) {
            Button {
                library.toggleFavorite(item)
                toast.show(isFav ? "已取消收藏" : "已加入收藏")
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isFav ? "heart.fill" : "heart")
                        .font(.system(size: 14, weight: .semibold))
                    Text(isFav ? "已收藏" : "收藏")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(isFav ? AnimeColor.pink : Color.primary.opacity(0.75))
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background {
                if isFav {
                    Capsule().fill(AnimeColor.pink.opacity(0.18))
                } else {
                    Capsule().fill(Color.white.opacity(0.14))
                }
            }
            }
            .buttonStyle(.plain)

            if let rec = history {
                AnimeMainButton(title: "继续观看 \(episodeName(rec.episode)) · \(shortTime(rec.position))",
                                icon: "play.fill",
                                enabled: !sources.isEmpty) {
                    let idx = sources.firstIndex { $0.play == rec.play && $0.quality == rec.quality } ?? sourceIndex
                    startPlay(sourceIndex: idx, episode: rec.episode)
                }
            } else {
                AnimeMainButton(title: "立即播放", icon: "play.fill", enabled: !sources.isEmpty) {
                    startPlay(sourceIndex: sourceIndex, episode: 0)
                }
            }
        }
    }

    // MARK: 播放线路

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                Text("播放线路")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.8))
                if buildingSources {
                    ProgressView().scaleEffect(0.7)
                    Text("正在探测画质…")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.4))
                }
                Spacer()
            }

            if sources.isEmpty && !buildingSources {
                Text("暂无可用线路")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.45))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                            let active = index == sourceIndex
                            Button {
                                guard !active else { return }
                                sourceIndex = index
                            } label: {
                                Text(source.name)
                                    .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                                    .foregroundStyle(active ? .white : Color.primary.opacity(0.78))
                                    .lineLimit(1)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background {
                                        if active {
                                            Capsule().fill(AnimeColor.blue)
                                        } else {
                                            Capsule().fill(Color.white.opacity(0.14))
                                        }
                                    }
                                    .overlay {
                                        Capsule().strokeBorder(active ? Color.clear : Color.white.opacity(0.28), lineWidth: 0.8)
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    // MARK: 剧集

    private var episodeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "list.number")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                Text("选集")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.8))
                if let s = currentSource {
                    Text("· \(s.episodes.count) 集")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.primary.opacity(0.4))
                }
                Spacer()
            }

            if let source = currentSource {
                LazyVGrid(columns: epColumns, spacing: 8) {
                    ForEach(Array(source.episodes.enumerated()), id: \.offset) { index, ep in
                        episodeButton(ep, index: index, source: source)
                    }
                }
            } else if buildingSources {
                Text("正在准备剧集…")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.4))
            }
        }
        .animeGlassCard(padding: 12, corner: 18)
    }

    private func episodeButton(_ ep: String, index: Int, source: AnimeSource) -> some View {
        let rec = history
        let watched = rec != nil && rec?.episode == index && rec?.play == source.play && rec?.quality == source.quality
        return Button {
            startPlay(sourceIndex: sourceIndex, episode: index)
        } label: {
            VStack(spacing: 3) {
                Text(ep)
                    .font(.system(size: 12, weight: watched ? .bold : .medium))
                    .foregroundStyle(watched ? .white : Color.primary.opacity(0.82))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if watched, let rec {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.3))
                            Capsule().fill(Color.white)
                                .frame(width: max(4, geo.size.width * rec.progress))
                        }
                    }
                    .frame(height: 2.5)
                    .padding(.horizontal, 8)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background {
                if watched {
                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(AnimeColor.blue)
                } else {
                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.12))
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(watched ? Color.clear : Color.white.opacity(0.25), lineWidth: 0.8)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: 简介

    private func synopsisCard(_ d: AnimeDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("剧情简介", systemImage: "text.alignleft")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                Spacer()
                if d.content.count > 90 {
                    Button(expanded ? "收起" : "展开") {
                        withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                    .buttonStyle(.plain)
                }
            }
            Text(d.content.isEmpty ? "暂无简介" : d.content)
                .font(.system(size: 12.5))
                .foregroundStyle(Color.primary.opacity(0.68))
                .lineSpacing(4)
                .lineLimit(expanded ? nil : 4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animeGlassCard(padding: 12, corner: 18)
    }

    // MARK: 逻辑

    private func load() async {
        loading = true
        errorText = nil
        do {
            let d = try await AnimeAPI.detail(id: item.id)
            await MainActor.run {
                detail = d
                loading = false
            }
            buildingSources = true
            let built = await AnimeAPI.buildSources(detail: d)
            await MainActor.run {
                sources = built
                buildingSources = false
                if let rec = library.record(for: item.id),
                   let idx = built.firstIndex(where: { $0.play == rec.play && $0.quality == rec.quality }) {
                    sourceIndex = idx
                } else {
                    sourceIndex = 0
                }
            }
            if autoResume, !didAutoResume, let rec = library.record(for: item.id) {
                didAutoResume = true
                await MainActor.run {
                    let idx = built.firstIndex { $0.play == rec.play && $0.quality == rec.quality } ?? sourceIndex
                    startPlay(sourceIndex: idx, episode: rec.episode)
                }
            }
        } catch {
            await MainActor.run {
                loading = false
                errorText = error.localizedDescription
            }
        }
    }

    private func startPlay(sourceIndex idx: Int, episode: Int) {
        guard sources.indices.contains(idx), let d = detail else { return }
        let source = sources[idx]
        guard source.episodes.indices.contains(episode) || episode >= 0 else { return }
        var resume = 0.0
        if let rec = library.record(for: item.id), rec.episode == episode, rec.play == source.play {
            resume = rec.position
        }
        playRequest = PlayRequest(animeId: item.id,
                                  animeName: d.name,
                                  pic: d.pic,
                                  source: source,
                                  startIndex: max(0, min(episode, max(0, source.episodes.count - 1))),
                                  resumePosition: resume)
    }

    private func episodeName(_ index: Int) -> String {
        if let s = sources.indices.contains(sourceIndex) ? sources[sourceIndex] : sources.first,
           s.episodes.indices.contains(index) {
            return s.episodes[index]
        }
        return "第 \(index + 1) 集"
    }

    private func shortTime(_ sec: Double) -> String {
        let s = Int(max(0, sec))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
