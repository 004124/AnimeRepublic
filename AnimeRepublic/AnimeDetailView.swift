import SwiftUI
import CoreImage

struct AnimeDetailView: View {
    let item: AnimeItem
    var autoResume: Bool = false

    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @EnvironmentObject private var store: SubscriptionStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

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
    @State private var posterAverage: UIColor?
    @State private var chromeToken = UUID().uuidString
    @State private var copyingLinks = false
    @State private var showBatchCopy = false
    @State private var batchSelection = Set<Int>()

    private let epColumns = [GridItem(.adaptive(minimum: 78), spacing: 8)]

    private var topSafeInset: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.safeAreaInsets.top ?? 47
    }
    private let fallbackSynopsis = "该影片由第三方公开网站收集并展示，本软件不存储，不参与，不传播工作，影片仅供在本地观看和鉴赏使用 安装软件24小时内删除 若有违规自行承担一切后果 若有侵权请联系GreasyTV删除相关影片 特此声明！"

    private var isFav: Bool { library.isFavorite(item.id) }
    private var history: WatchRecord? { library.record(for: item.id) }
    /// 聚合搜索/收藏带过来的源；为空时回退当前首页源
    private var itemSite: TVBoxSite? {
        if !item.siteKey.isEmpty, let site = store.site(subID: item.siteSubID, key: item.siteKey) {
            return site
        }
        // 首页列表项未携带 siteKey，使用当前选中的源，确保后台播放器设置能生效
        if let ctx = store.activeSiteContext {
            return store.site(subID: ctx.subID, key: ctx.key)
        }
        return store.activeSite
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

    private var baseColor: Color {
        // 统一使用与设置页一致的系统分组背景
        Color(uiColor: .systemGroupedBackground)
    }

    private func blend(_ a: UIColor, with b: UIColor, ratio: CGFloat) -> UIColor {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let t = max(0, min(1, ratio))
        return UIColor(red: ar * (1 - t) + br * t,
                       green: ag * (1 - t) + bg * t,
                       blue: ab * (1 - t) + bb * t,
                       alpha: 1)
    }

    private func averageUIColor(_ image: UIImage) -> UIColor? {
        guard let ci = CIImage(image: image) else { return nil }
        let extent = ci.extent
        guard let filter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: ci,
            kCIInputExtentKey: CIVector(cgRect: extent)
        ]), let output = filter.outputImage else { return nil }
        let context = CIContext()
        guard let cg = context.createCGImage(output, from: CGRect(x: 0, y: 0, width: 1, height: 1)),
              let data = cg.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else { return nil }
        // CIAreaAverage 输出通常为 RGBA8 / BGRA8，取中间值做兜底
        let r = CGFloat(ptr[0]) / 255.0, g = CGFloat(ptr[1]) / 255.0, b = CGFloat(ptr[2]) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                baseColor.ignoresSafeArea(edges: .all)
                ScrollView(showsIndicators: false) {
                    ZStack(alignment: .top) {
                        heroBackdrop(width: geo.size.width, height: max(700, geo.size.height))
                        VStack(spacing: 14) {
                            if loading && detail == nil {
                                VStack(spacing: 12) {
                                    ProgressView()
                                    Text(L("正在加载详情…"))
                                        .font(AnimeFont.s(size: 12))
                                        .foregroundStyle(Color.primary.opacity(0.45))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.top, 150)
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
                                .frame(maxWidth: .infinity)
                                .padding(.top, 150)
                            } else if let detail {
                                // 上半部分留给清晰海报主画面
                                Spacer().frame(height: max(320, geo.size.height * 0.46))
                                heroInfo(detail)
                                detailsCard(detail)
                                sourceSection
                                episodeSection
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 50)
                    }
                    .frame(width: geo.size.width, alignment: .top)
                }
                .frame(width: geo.size.width)
                .clipped()
                .ignoresSafeArea(edges: [.top, .bottom])
                .compatZeroTopContentMargin()
            }
            .frame(width: geo.size.width)
            .frame(maxHeight: .infinity)
            .clipped()

            VStack {
                HStack {
                    AnimeNavCircleButton(icon: "chevron.left", liquidGlass: true) { dismiss() }
                    Spacer()
                    if store.remoteCopyMovieEnabled {
                        AnimeNavCircleButton(icon: copyingLinks ? "hourglass" : "doc.on.doc", liquidGlass: true) {
                            copyMovieLinks()
                        }
                        .accessibilityLabel("复制影片链接")
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.leading, 14)
                .padding(.trailing, 14)
                .padding(.top, topSafeInset + 6)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .ignoresSafeArea(edges: [.top, .bottom])
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .fullScreenCover(item: $playRequest) { req in
            AnimePlayerView(request: req, onClose: { playRequest = nil })
                .environmentObject(library)
        }
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environment(\.layoutDirection, .leftToRight)
                .environmentObject(library)
        }
        .task(id: item.id) {
            if detail == nil { await load() }
        }
        .task(id: detail?.pic ?? item.pic) {
            let url = detail?.pic ?? item.pic
            if url.isEmpty { coverImage = nil; posterAverage = nil; return }
            let img = await AnimeImageLoader.shared.load(url, maxPixel: 900)
            coverImage = img
            if let img { posterAverage = averageUIColor(img) } else { posterAverage = nil }
        }
        .sheet(isPresented: $showBatchCopy) {
            EpisodeBatchCopySheet(
                episodes: currentSource?.episodes ?? [],
                selected: $batchSelection,
                copying: copyingLinks,
                onCopy: { indices in
                    showBatchCopy = false
                    copyMovieLinks(indices: indices)
                }
            )
        }
        .onAppear {
            AppChromeState.shared.hideDock(chromeToken)
            AnimeTabBarFix.forceHidden()
        }
        .onDisappear {
            AppChromeState.shared.showDock(chromeToken)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                if AppChromeState.shared.hasHiddenPages {
                    AnimeTabBarFix.forceHidden()
                } else {
                    AnimeTabBarFix.forceVisible()
                }
            }
        }
    }

    // MARK: 复制影片播放直链

    private func copyMovieLinks(indices: [Int]? = nil) {
        guard !copyingLinks else { return }
        guard let source = currentSource, !source.episodes.isEmpty else {
            toast.show(L("正在加载播放线路，请稍后再试"))
            return
        }
        let picked = (indices ?? Array(source.episodes.indices)).filter { source.episodes.indices.contains($0) }
        guard !picked.isEmpty else {
            toast.show(L("请先选择要复制的剧集"))
            return
        }
        copyingLinks = true
        toast.show(L("正在解析播放直链…"))
        let vid = item.id
        Task {
            let pairs = await resolveDirectLinks(source: source, indices: picked, vid: vid)
            await MainActor.run {
                copyingLinks = false
                guard !pairs.isEmpty else {
                    toast.show(L("播放直链解析失败，请稍后重试"))
                    return
                }
                let name = detail?.name ?? item.name
                let pic = detail?.pic ?? item.pic
                let text = buildCopyText(name: name, pic: pic, links: pairs)
                UIPasteboard.general.string = text
                let failed = picked.count - pairs.count
                if failed > 0 {
                    toast.show(String(format: L("已复制 %d 集播放直链，%d 集解析失败"), pairs.count, failed))
                } else {
                    toast.show(String(format: L("已复制 %d 集播放直链"), pairs.count))
                }
            }
        }
    }

    private func resolveDirectLinks(source: AnimeSource, indices: [Int], vid: String) async -> [(Int, String)] {
        var resolved: [Int: String] = [:]
        await withTaskGroup(of: (Int, String?).self) { group in
            var next = 0
            let workerCount = min(5, indices.count)
            for _ in 0..<workerCount {
                let idx = indices[next]
                next += 1
                group.addTask {
                    do {
                        let url = try await AnimeURLResolver.resolve(source: source, index: idx, vid: vid)
                        return (idx, AnimeURLResolver.cleanURL(url))
                    } catch {
                        return (idx, nil)
                    }
                }
            }
            for await item in group {
                if let url = item.1 { resolved[item.0] = url }
                if next < indices.count {
                    let idx = indices[next]
                    next += 1
                    group.addTask {
                        do {
                            let url = try await AnimeURLResolver.resolve(source: source, index: idx, vid: vid)
                            return (idx, AnimeURLResolver.cleanURL(url))
                        } catch {
                            return (idx, nil)
                        }
                    }
                }
            }
        }
        return indices.compactMap { idx in resolved[idx].map { (idx, $0) } }
    }

    private func buildCopyText(name: String, pic: String, links: [(Int, String)]) -> String {
        var lines = [
            "影片昵称：\(name)",
            "封面链接：\(pic)",
            "影片链接："
        ]
        for (idx, url) in links {
            lines.append("\(chineseEpisodeLabel(idx + 1))：\(url)")
        }
        return lines.joined(separator: "\n")
    }

    private func chineseEpisodeLabel(_ number: Int) -> String {
        "第\(chineseNumber(number))集"
    }

    private func chineseNumber(_ value: Int) -> String {
        let digits = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        guard value > 0 else { return "\(value)" }
        if value < 10 { return digits[value] }
        if value < 20 {
            return "十" + (value % 10 == 0 ? "" : digits[value % 10])
        }
        if value < 100 {
            let tens = value / 10, ones = value % 10
            return digits[tens] + "十" + (ones == 0 ? "" : digits[ones])
        }
        if value < 1000 {
            let hundreds = value / 100, rem = value % 100
            var text = digits[hundreds] + "百"
            if rem == 0 { return text }
            if rem < 10 { return text + "零" + digits[rem] }
            if rem < 20 { return text + "一十" + (rem % 10 == 0 ? "" : digits[rem % 10]) }
            return text + digits[rem / 10] + "十" + (rem % 10 == 0 ? "" : digits[rem % 10])
        }
        if value < 10000 {
            let thousands = value / 1000, rem = value % 1000
            var text = digits[thousands] + "千"
            if rem == 0 { return text }
            if rem < 100 {
                if rem < 10 { return text + "零" + digits[rem] }
                if rem < 20 { return text + "零一十" + (rem % 10 == 0 ? "" : digits[rem % 10]) }
                return text + "零" + digits[rem / 10] + "十" + (rem % 10 == 0 ? "" : digits[rem % 10])
            }
            return text + chineseNumber(rem)
        }
        return "\(value)"
    }

    // MARK: 全屏头部背景（上半清晰海报 → 下半模糊延伸 → 海报取色底色）

    private func heroBackdrop(width: CGFloat, height: CGFloat) -> some View {
        let posterHeight = height * 0.60
        return ZStack(alignment: .top) {
            baseColor

            if let coverImage {
                // 海报模糊延伸：铺在主体下方，向下渐渐融进取色底色
                Image(uiImage: coverImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
                    .blur(radius: 42)
                    .opacity(0.68)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .clear, location: 0.40),
                                .init(color: .black, location: 0.62),
                                .init(color: .black.opacity(0.75), location: 0.86),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    )

                // 顶部清晰海报主体：占据上半屏，底部渐隐
                Image(uiImage: coverImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: posterHeight, alignment: .top)
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.72),
                                .init(color: .black.opacity(0.35), location: 0.88),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
            }

            // 从清晰海报向底部取色底色过渡
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.34),
                    .init(color: baseColor.opacity(0.30), location: 0.48),
                    .init(color: baseColor.opacity(0.86), location: 0.60),
                    .init(color: baseColor, location: 0.68),
                    .init(color: baseColor, location: 1.0)
                ],
                startPoint: .top, endPoint: .bottom
            )
            .frame(width: width, height: height)
            .allowsHitTesting(false)
        }
        .frame(width: width, height: height)
        .clipped()
    }

    // MARK: 头部文字/按钮区（位于海报下半部分，透明无卡片）

    private func heroInfo(_ d: AnimeDetail) -> some View {
        VStack(spacing: 11) {
            Text(d.name)
                .font(AnimeFont.movieTitle(d.name, size: 25))
                .foregroundStyle(Color.primary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.78)
                .padding(.horizontal, 4)

            let meta = [d.year, d.area, d.remark].filter { !$0.isEmpty }
            if !meta.isEmpty {
                HStack(spacing: 7) {
                    ForEach(Array(meta.enumerated()), id: \.offset) { _, text in
                        Text(text)
                            .font(AnimeFont.s(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.80))
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.7)
                            }
                    }
                }
            }

            actionRow(d)
        }
        .frame(maxWidth: .infinity)
    }

    private func actionButtonBackground(_ color: Color, active: Bool = false) -> some View {
        Circle()
            .fill(active ? color.opacity(0.88) : Color.primary.opacity(0.09))
            .overlay {
                Circle().strokeBorder(Color.primary.opacity(active ? 0.22 : 0.14), lineWidth: 1)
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
                    .foregroundStyle(isFav ? .white : Color.primary.opacity(0.85))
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
                    .foregroundStyle(Color.primary.opacity(0.85))
                    .frame(width: 48, height: 48)
                    .background(actionButtonBackground(Color.primary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("分享")
        }
        .padding(.horizontal, 2)
    }

    private func shareText(_ d: AnimeDetail) -> String {
        let raw = d.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let desc = raw.isEmpty ? fallbackSynopsis : raw
        let short = desc.count > 80 ? String(desc.prefix(80)) + "…" : desc
        return "\(d.name)\n\(short)\n来自 Greasy TV"
    }

    // MARK: 影片详情

    private func detailsCard(_ d: AnimeDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(AnimeFont.s(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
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
                            .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider().overlay(Color.primary.opacity(0.08))

            let trimmedContent = d.content.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayContent = trimmedContent.isEmpty ? fallbackSynopsis : trimmedContent
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(L("剧情简介"), systemImage: "text.alignleft")
                        .font(AnimeFont.s(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
                    Spacer()
                    if displayContent.count > 90 {
                        Button(expanded ? "收起" : "展开") {
                            withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                        }
                        .font(AnimeFont.s(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
                        .buttonStyle(.plain)
                    }
                }
                Text(displayContent)
                    .font(AnimeFont.s(size: 12.5))
                    .foregroundStyle(Color.primary.opacity(0.68))
                    .lineSpacing(4)
                    .lineLimit(expanded ? nil : 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: 播放线路

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.stack.fill")
                    .font(AnimeFont.s(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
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
                                    .font(AnimeFont.s(size: 13, weight: active ? .bold : .medium))
                                    .foregroundStyle(active ? Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0) : Color.primary.opacity(0.58))
                                    .lineLimit(1)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 8)
                                    .contentShape(Rectangle())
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
                    .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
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
                        .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0).opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    if store.remoteCopyMovieEnabled {
                        Button {
                            batchSelection = Set(source.episodes.indices)
                            showBatchCopy = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "checklist")
                                    .font(AnimeFont.s(size: 10.5, weight: .bold))
                                Text(L("批量复制"))
                                    .font(AnimeFont.s(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0).opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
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
        .padding(.vertical, 4)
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
                    .foregroundStyle(watched ? Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0) : Color.primary.opacity(0.82))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 82)
            .frame(height: 42)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(watched ? Color.primary.opacity(0.06) : Color.primary.opacity(0.08))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(watched ? Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0).opacity(0.45) : Color.primary.opacity(0.12), lineWidth: 0.8)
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
                    .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
                Spacer()
                if d.content.count > 90 {
                    Button(expanded ? "收起" : "展开") {
                        withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                    }
                    .font(AnimeFont.s(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 10.0 / 255.0, green: 252.0 / 255.0, blue: 131.0 / 255.0))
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
        let site = itemSite
        var lastError: Error?
        for attempt in 0..<2 {
            do {
                let d = try await ContentService.detail(id: item.id, site: site)
                await MainActor.run {
                    detail = d
                    loading = false
                    errorText = nil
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
                        // 默认选择最高画质线路
                        sourceIndex = bestSourceIndex(in: built)
                    }
                }
                if autoResume, !didAutoResume, let rec = library.record(for: item.id) {
                    didAutoResume = true
                    await MainActor.run {
                        let idx = built.firstIndex { $0.play == rec.play && $0.quality == rec.quality } ?? sourceIndex
                        startPlay(sourceIndex: idx, episode: rec.episode)
                    }
                }
                return
            } catch {
                lastError = error
                if attempt == 0 {
                    // 部分 drpy / 远程源首次详情请求可能超时，自动重试一次
                    try? await Task.sleep(nanoseconds: 350_000_000)
                }
            }
        }
        await MainActor.run {
            loading = false
            buildingSources = false
            errorText = lastError?.localizedDescription ?? "影片详情加载失败"
        }
    }

    /// 按画质排序取最高分线路；无画质信息时保持第一条
    private func bestSourceIndex(in list: [AnimeSource]) -> Int {
        guard !list.isEmpty else { return 0 }
        var best = 0
        var bestRank = AnimeAPI.qualityRank(list[0].quality)
        if bestRank == 0, !list[0].name.isEmpty {
            bestRank = AnimeAPI.qualityRank(list[0].name)
        }
        for i in 1..<list.count {
            var rank = AnimeAPI.qualityRank(list[i].quality)
            if rank == 0, !list[i].name.isEmpty { rank = AnimeAPI.qualityRank(list[i].name) }
            if rank > bestRank {
                best = i
                bestRank = rank
            }
        }
        return best
    }

    private func startPlay(sourceIndex idx: Int, episode: Int) {
        guard sources.indices.contains(idx), let d = detail else { return }
        let source = sources[idx]
        guard source.episodes.indices.contains(episode) || episode >= 0 else { return }
        // 后台可指定播放器类型：music=音乐播放器，video=普通视频播放器，auto=按源自动判断
        let autoMusic = itemSite?.isHanxiaoquan == true || source.directURLs.contains { $0.hasPrefix("kuwo:") }
        let playerMode = itemSite?.playerMode ?? "auto"
        let isMusic: Bool
        if playerMode == "music" {
            isMusic = true
        } else if playerMode == "video" {
            isMusic = false
        } else {
            isMusic = autoMusic
        }
        if isMusic {
            var musicResume = 0.0
            if PlayerPrefs.resumeProgress, let rec = library.record(for: item.id), rec.episode == episode {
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
        if PlayerPrefs.resumeProgress, let rec = library.record(for: item.id), rec.episode == episode, rec.play == source.play {
            resume = rec.position
        }
        // 按「默认横屏/竖屏」设置提前切换方向，避免全屏播放页出现时方向闪烁
        let preferLandscape = PlayerPrefs.defaultLandscape
        AnimeAppDelegate.orientationLock = preferLandscape ? .landscapeRight : .portrait
        AnimeOrientation.force(preferLandscape ? .landscapeRight : .portrait)
        MusicPlayerViewModel.shared.pauseForVideo()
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

// MARK: - 批量选择剧集复制直链

struct EpisodeBatchCopySheet: View {
    let episodes: [String]
    @Binding var selected: Set<Int>
    let copying: Bool
    let onCopy: ([Int]) -> Void

    @Environment(\.dismiss) private var dismiss
    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 8)]
    private let accent = AnimeColor.blue

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Button(L(selected.count == episodes.count ? "取消全选" : "全选")) {
                        if selected.count == episodes.count {
                            selected.removeAll()
                        } else {
                            selected = Set(episodes.indices)
                        }
                    }
                    .font(AnimeFont.s(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
                    Spacer()
                    Text(String(format: L("已选 %d / %d 集"), selected.count, episodes.count))
                        .font(AnimeFont.s(size: 12, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.55))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(episodes.indices, id: \.self) { idx in
                            let isOn = selected.contains(idx)
                            Button {
                                if isOn { selected.remove(idx) } else { selected.insert(idx) }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                        .font(AnimeFont.s(size: 13, weight: .semibold))
                                    Text(episodes[idx])
                                        .font(AnimeFont.s(size: 12, weight: isOn ? .bold : .medium))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                }
                                .foregroundStyle(isOn ? accent : Color.primary.opacity(0.82))
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(Color.primary.opacity(isOn ? 0.09 : 0.05),
                                            in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(isOn ? accent.opacity(0.5) : Color.primary.opacity(0.10), lineWidth: 0.8)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }

                Button {
                    onCopy(selected.sorted())
                } label: {
                    HStack(spacing: 7) {
                        if copying { ProgressView().tint(.white) }
                        Image(systemName: "doc.on.doc.fill")
                        Text(copying ? L("正在解析播放直链…") : String(format: L("复制选中剧集直链（%d）"), selected.count))
                    }
                    .font(AnimeFont.s(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background((selected.isEmpty || copying) ? Color.gray.opacity(0.45) : accent,
                                in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(selected.isEmpty || copying)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }
            .navigationTitle(L("批量选择复制"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("关闭")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
