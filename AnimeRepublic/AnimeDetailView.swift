import SwiftUI

struct AnimeDetailView: View {
    let item: AnimeItem
    var autoResume: Bool = false

    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @EnvironmentObject private var store: SubscriptionStore

    @State private var detail: AnimeDetail?
    @State private var sources: [AnimeSource] = []
    @State private var sourceIndex = 0
    @State private var loading = true
    @State private var buildingSources = false
    @State private var errorText: String?
    @State private var expanded = false
    @State private var playRequest: PlayRequest?
    @State private var musicRequest: MusicPlayRequest?
    @State private var didAutoResume = false
    @State private var episodeReversed = false
    @State private var coverImage: UIImage?
    @State private var chromeToken = UUID().uuidString

    private let epColumns = [GridItem(.adaptive(minimum: 78), spacing: 8)]

    private var isFav: Bool { library.isFavorite(item.id) }
    private var history: WatchRecord? { library.record(for: item.id) }
    /// 聚合搜索/收藏带过来的源；为空时回退当前首页源
    private var itemSite: TVBoxSite? {
        store.site(subID: item.siteSubID, key: item.siteKey)
    }

    private var itemSiteContext: (subID: String, key: String, name: String) {
        if !item.siteKey.isEmpty {
            return (item.siteSubID, item.siteKey, item.siteName)
        }
        if let ctx = store.activeSiteContext {
            return ctx
        }
        return ("", "", "")
    }
    private var currentSource: AnimeSource? {
        sources.indices.contains(sourceIndex) ? sources[sourceIndex] : nil
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                detailBackground
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 14) {
                        if loading && detail == nil {
                            VStack(spacing: 12) {
                                ProgressView()
                                Text(L("正在加载详情…"))
                                    .font(AnimeFont.s(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                            }
                            .padding(.top, 90)
                            .padding(.horizontal, 16)
                        } else if let errorText, detail == nil {
                            VStack(spacing: 12) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(AnimeFont.s(size: 30))
                                    .foregroundStyle(AnimeColor.orange)
                                Text(errorText)
                                    .font(AnimeFont.s(size: 13))
                                    .foregroundStyle(Color.primary.opacity(0.6))
                                    .multilineTextAlignment(.center)
                                AnimeMainButton(title: "重试", icon: "arrow.clockwise") {
                                    Task { await load() }
                                }
                                .frame(width: 130)
                            }
                            .padding(.top, 80)
                            .padding(.horizontal, 16)
                        } else if let detail {
                            heroCover(detail, height: max(360, geo.size.height * 0.52))
                            detailsCard(detail)
                                .padding(.horizontal, 16)
                            sourceSection
                                .padding(.horizontal, 16)
                            episodeSection
                                .padding(.horizontal, 16)
                        }
                    }
                    .padding(.top, 0)
                    .padding(.bottom, 50)
                }
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(detail?.name ?? item.name)
                    .font(AnimeFont.s(size: 17, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
            }
        }
        .fullScreenCover(item: $playRequest) { req in
            AnimePlayerView(request: req, onClose: { playRequest = nil })
                .environmentObject(library)
        }
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environmentObject(library)
        }
        .task {
            if detail == nil { await load() }
        }
        .task(id: detail?.pic ?? item.pic) {
            let url = detail?.pic ?? item.pic
            if url.isEmpty { coverImage = nil; return }
            coverImage = await AnimeImageLoader.shared.load(url, maxPixel: 900)
        }
        .onAppear { AppChromeState.shared.hideDock(chromeToken) }
        .onDisappear { AppChromeState.shared.showDock(chromeToken) }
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

    // MARK: 头部（半屏海报 + 模糊背景延伸 + 年份/地区/备注 + 播放/收藏/分享）

    private func heroCover(_ d: AnimeDetail, height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            // 封面图：顶部到屏幕中间，半屏显示
            Group {
                if let coverImage {
                    Image(uiImage: coverImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    Rectangle().fill(Color.primary.opacity(0.10))
                }
            }
            .frame(width: UIScreen.main.bounds.width, height: height)
            .clipped()

            // 底部渐变压暗，保证白色文字在深色/浅色模式都清晰
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.18), location: 0.0),
                    .init(color: Color.clear, location: 0.28),
                    .init(color: Color.black.opacity(0.42), location: 0.58),
                    .init(color: Color.black.opacity(0.82), location: 0.84),
                    .init(color: Color.black.opacity(0.96), location: 1.0)
                ],
                startPoint: .top, endPoint: .bottom
            )
            .frame(width: UIScreen.main.bounds.width, height: height)
            .allowsHitTesting(false)

            VStack(spacing: 10) {
                Spacer(minLength: 0)

                // 标题
                Text(d.name)
                    .font(AnimeFont.s(size: 25, weight: .heavy))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.78)
                    .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 3)
                    .padding(.horizontal, 4)

                // 播放按钮上方信息：年份 · 地区 · 时长/评分（remark）
                let meta = [d.year, d.area, d.remark].filter { !$0.isEmpty }
                if !meta.isEmpty {
                    HStack(spacing: 7) {
                        ForEach(Array(meta.enumerated()), id: \.offset) { _, text in
                            Text(text)
                                .font(AnimeFont.s(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.16), in: Capsule())
                                .overlay {
                                    Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.7)
                                }
                        }
                    }
                }

                actionRow(d)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .frame(width: UIScreen.main.bounds.width, height: height)
        .clipped()
    }

    private func actionButtonBackground(_ color: Color, active: Bool = false) -> some View {
        Circle()
            .fill(active ? color.opacity(0.85) : Color.black.opacity(0.38))
            .overlay {
                Circle().strokeBorder(Color.white.opacity(active ? 0.35 : 0.28), lineWidth: 1)
            }
    }

    private func actionRow(_ d: AnimeDetail) -> some View {
        HStack(spacing: 14) {
            // 收藏
            Button {
                let wasFavorite = isFav
                library.toggleFavorite(item)
                toast.show(wasFavorite ? "已取消收藏" : "已加入收藏")
            } label: {
                Image(systemName: isFav ? "heart.fill" : "heart")
                    .font(AnimeFont.s(size: 18, weight: .semibold))
                    .foregroundStyle(isFav ? .white : .white.opacity(0.95))
                    .frame(width: 48, height: 48)
                    .background(actionButtonBackground(AnimeColor.pink, active: isFav))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFav ? "已收藏" : "收藏")

            // 播放按钮：白色背景 + 黑色文字，仅显示「播放」
            Button {
                if let rec = history {
                    let idx = sources.firstIndex { $0.play == rec.play && $0.quality == rec.quality } ?? sourceIndex
                    startPlay(sourceIndex: idx, episode: rec.episode)
                } else {
                    startPlay(sourceIndex: sourceIndex, episode: 0)
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "play.fill")
                        .font(AnimeFont.s(size: 15, weight: .bold))
                    Text("播放")
                        .font(AnimeFont.s(size: 16, weight: .bold))
                }
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Color.white, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
                }
                .shadow(color: Color.black.opacity(sources.isEmpty ? 0 : 0.28), radius: 12, x: 0, y: 6)
            }
            .buttonStyle(.plain)
            .disabled(sources.isEmpty)
            .opacity(sources.isEmpty ? 0.45 : 1)

            // 分享
            ShareLink(item: shareText(d)) {
                Image(systemName: "square.and.arrow.up")
                    .font(AnimeFont.s(size: 17, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .frame(width: 48, height: 48)
                    .background(actionButtonBackground(.white))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("分享")
        }
        .padding(.horizontal, 2)
    }

    private func shareText(_ d: AnimeDetail) -> String {
        let desc = d.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let short = desc.count > 80 ? String(desc.prefix(80)) + "…" : desc
        return "\(d.name)\n\(short)\n来自 Greasy TV"
    }

    // MARK: 影片详情

    private func detailsCard(_ d: AnimeDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(AnimeFont.s(size: 12, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                Text(L("影片详情"))
                    .font(AnimeFont.s(size: 13.5, weight: .bold))
                    .foregroundStyle(Color.primary.opacity(0.86))
                Spacer()
            }

            if !d.director.isEmpty || !d.actor.isEmpty || history != nil {
                VStack(alignment: .leading, spacing: 5) {
                    if !d.director.isEmpty {
                        Text("导演：\(d.director)")
                            .font(AnimeFont.s(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.55))
                            .lineLimit(2)
                    }
                    if !d.actor.isEmpty {
                        Text("主演 / 声优：\(d.actor)")
                            .font(AnimeFont.s(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.55))
                            .lineLimit(3)
                    }
                    if let rec = history {
                        Text("看到 \(episodeName(rec.episode)) · \(rec.residualText)")
                            .font(AnimeFont.s(size: 12, weight: .semibold))
                            .foregroundStyle(AnimeColor.blue)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider().overlay(Color.primary.opacity(0.08))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(L("剧情简介"), systemImage: "text.alignleft")
                        .font(AnimeFont.s(size: 12.5, weight: .semibold))
                        .foregroundStyle(AnimeColor.blue)
                    Spacer()
                    if d.content.count > 90 {
                        Button(expanded ? "收起" : "展开") {
                            withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                        }
                        .font(AnimeFont.s(size: 12, weight: .semibold))
                        .foregroundStyle(AnimeColor.blue)
                        .buttonStyle(.plain)
                    }
                }
                Text(d.content.isEmpty ? "暂无简介" : d.content)
                    .font(AnimeFont.s(size: 12.5))
                    .foregroundStyle(Color.primary.opacity(0.68))
                    .lineSpacing(4)
                    .lineLimit(expanded ? nil : 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .animeGlassCard(padding: 14, corner: 20)
    }

    // MARK: 播放线路

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.stack.fill")
                    .font(AnimeFont.s(size: 11.5, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                Text(L("播放线路"))
                    .font(AnimeFont.s(size: 13, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.8))
                if buildingSources {
                    ProgressView().scaleEffect(0.7)
                    Text(L("正在探测画质…"))
                        .font(AnimeFont.s(size: 11))
                        .foregroundStyle(Color.primary.opacity(0.4))
                }
                Spacer()
            }

            if sources.isEmpty && !buildingSources {
                Text(L("暂无可用线路"))
                    .font(AnimeFont.s(size: 12))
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
                                    .font(AnimeFont.s(size: 12.5, weight: active ? .semibold : .medium))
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
                    .font(AnimeFont.s(size: 11.5, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                Text(L("选集"))
                    .font(AnimeFont.s(size: 13, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.8))
                if let s = currentSource {
                    Text("· \(s.episodes.count) 集")
                        .font(AnimeFont.s(size: 12))
                        .foregroundStyle(Color.primary.opacity(0.4))
                }
                Spacer()
                if let source = currentSource, source.episodes.count > 1 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { episodeReversed.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(AnimeFont.s(size: 10.5, weight: .bold))
                            Text(episodeReversed ? "正序" : "倒序")
                                .font(AnimeFont.s(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(AnimeColor.blue)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(AnimeColor.blue.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if let source = currentSource {
                let ordered = episodeReversed
                    ? Array(source.episodes.indices.reversed())
                    : Array(source.episodes.indices)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ordered, id: \.self) { index in
                            episodeButton(source.episodes[index], index: index, source: source)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } else if buildingSources {
                Text(L("正在准备剧集…"))
                    .font(AnimeFont.s(size: 12))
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
                    .font(AnimeFont.s(size: 12, weight: watched ? .bold : .medium))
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
            .frame(width: 82)
            .frame(height: 42)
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
                Label(L("剧情简介"), systemImage: "text.alignleft")
                    .font(AnimeFont.s(size: 13, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                Spacer()
                if d.content.count > 90 {
                    Button(expanded ? "收起" : "展开") {
                        withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                    }
                    .font(AnimeFont.s(size: 12, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                    .buttonStyle(.plain)
                }
            }
            Text(d.content.isEmpty ? "暂无简介" : d.content)
                .font(AnimeFont.s(size: 12.5))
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
            let site = itemSite
            let d = try await ContentService.detail(id: item.id, site: site)
            await MainActor.run {
                detail = d
                loading = false
            }
            buildingSources = true
            let built = await ContentService.buildSources(detail: d, site: site)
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
        // 音乐源（酷我歌手歌曲）走 Apple Music 风格音乐播放器，不切横屏
        let isMusic = itemSite?.isHanxiaoquan == true || source.directURLs.contains { $0.hasPrefix("kuwo:") }
        if isMusic {
            var musicResume = 0.0
            if let rec = library.record(for: item.id), rec.episode == episode {
                musicResume = rec.position
            }
            let ctx = itemSiteContext
            musicRequest = MusicPlayRequest(animeId: item.id,
                                            name: d.name,
                                            pic: d.pic.isEmpty ? item.pic : d.pic,
                                            source: source,
                                            startIndex: max(0, min(episode, max(0, source.episodes.count - 1))),
                                            resumePosition: musicResume,
                                            siteSubID: ctx.subID,
                                            siteKey: ctx.key,
                                            siteName: ctx.name)
            return
        }
        var resume = 0.0
        if let rec = library.record(for: item.id), rec.episode == episode, rec.play == source.play {
            resume = rec.position
        }
        // 播放前先切横屏，避免全屏播放页出现时还竖屏几秒
        AnimeAppDelegate.orientationLock = .landscapeRight
        AnimeOrientation.force(.landscapeRight)
        let ctx = itemSiteContext
        playRequest = PlayRequest(animeId: item.id,
                                  animeName: d.name,
                                  pic: d.pic,
                                  source: source,
                                  startIndex: max(0, min(episode, max(0, source.episodes.count - 1))),
                                  resumePosition: resume,
                                  siteSubID: ctx.subID,
                                  siteKey: ctx.key,
                                  siteName: ctx.name)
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
