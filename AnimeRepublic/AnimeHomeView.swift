import SwiftUI
import UIKit
import QuartzCore
import CoreImage.CIFilterBuiltins

// MARK: - 首页路由

enum HomeRoute: Hashable {
    case search
    case detail(AnimeItem)
    case resume(AnimeItem)
}

private struct HomeScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// MARK: - 首页

private extension View {
    @ViewBuilder
    func animeZeroTopContentMargin() -> some View {
        if #available(iOS 17.0, *) {
            self.contentMargins(.top, 0, for: .scrollContent)
        } else {
            self
        }
    }
}

private final class HomeScrollProbeView: UIView {
    var onOffsetChange: ((CGFloat) -> Void)?
    private weak var observedScrollView: UIScrollView?
    private var observation: NSKeyValueObservation?

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        DispatchQueue.main.async { [weak self] in self?.attachIfNeeded() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        DispatchQueue.main.async { [weak self] in self?.attachIfNeeded() }
    }

    func attachIfNeeded() {
        var current: UIView? = superview
        while let view = current {
            if let scrollView = view as? UIScrollView {
                if observedScrollView !== scrollView {
                    observation?.invalidate()
                    observedScrollView = scrollView
                    observation = scrollView.observe(\.contentOffset, options: [.initial, .new]) { [weak self] sv, _ in
                        let offset = sv.contentOffset.y + sv.adjustedContentInset.top
                        DispatchQueue.main.async {
                            self?.onOffsetChange?(offset)
                        }
                    }
                }
                return
            }
            current = view.superview
        }
    }
}

private struct HomeScrollProbe: UIViewRepresentable {
    let onOffsetChange: (CGFloat) -> Void

    func makeUIView(context: Context) -> HomeScrollProbeView {
        let view = HomeScrollProbeView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.onOffsetChange = onOffsetChange
        return view
    }

    func updateUIView(_ view: HomeScrollProbeView, context: Context) {
        view.onOffsetChange = onOffsetChange
        view.attachIfNeeded()
    }
}

// MARK: - 顶栏渐进模糊（仅作用于顶栏自身范围：底缘最弱 → 向上渐强，无渐变遮罩/黑色叠层/底部压线）

private enum AnimeProgressiveBlurMask {
    /// variableBlur 蒙版：顶部 alpha=1（最大模糊半径），底部 alpha=0（完全清晰）
    static func vertical() -> CGImage? {
        let width: CGFloat = 8
        let height: CGFloat = 128
        let gradient = CIFilter.linearGradient()
        gradient.color0 = CIColor(red: 0, green: 0, blue: 0, alpha: 1)
        gradient.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
        gradient.point0 = CGPoint(x: 0, y: height)
        gradient.point1 = CGPoint(x: 0, y: 0)
        guard let output = gradient.outputImage else { return nil }
        return CIContext().createCGImage(output, from: CGRect(x: 0, y: 0, width: width, height: height))
    }
}

private final class AnimeProgressiveBlurView: UIVisualEffectView {
    private weak var backdropLayer: CALayer?

    init(maxBlurRadius: CGFloat) {
        super.init(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
        isUserInteractionEnabled = false
        backgroundColor = .clear
        applyVariableBlur(maxBlurRadius: maxBlurRadius)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func applyVariableBlur(maxBlurRadius: CGFloat) {
        guard let filterClass = NSClassFromString("CAFilter") as? NSObject.Type,
              let filter = filterClass.perform(NSSelectorFromString("filterWithType:"), with: "variableBlur" as NSString)?.takeUnretainedValue() as? NSObject,
              let mask = AnimeProgressiveBlurMask.vertical(),
              let backdropView = subviews.first(where: { String(describing: type(of: $0)).lowercased().contains("backdrop") }) ?? subviews.first,
              let layer = backdropView.layer else { return }

        filter.setValue(maxBlurRadius, forKey: "inputRadius")
        filter.setValue(mask, forKey: "inputMaskImage")
        filter.setValue(true, forKey: "inputNormalizeEdges")

        // 只用 variableBlur 替换系统材质滤镜，去掉材质调色层，避免出现透明→黑的渐变观感
        layer.filters = [filter]
        backdropLayer = layer
        for subview in subviews where subview !== backdropView {
            subview.alpha = 0
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window, let backdropLayer else { return }
        // 修复未模糊边缘的像素化
        backdropLayer.setValue(window.traitCollection.displayScale, forKey: "scale")
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        // 不调用 super，避免系统材质视图在 trait 变化时崩溃
    }
}

private struct AnimeTopBlurView: UIViewRepresentable {
    let progress: CGFloat

    func makeUIView(context: Context) -> AnimeProgressiveBlurView {
        let view = AnimeProgressiveBlurView(maxBlurRadius: 24)
        view.alpha = max(0, min(1, progress))
        return view
    }

    func updateUIView(_ view: AnimeProgressiveBlurView, context: Context) {
        view.alpha = max(0, min(1, progress))
    }
}

struct AnimeHomeView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var library: AnimeLibrary
    @ObservedObject private var dockState = MusicDockState.shared
    @State private var homeTopY: CGFloat?
    @State private var channels: [AnimeChannel] = []
    @State private var selectedChannelID: String = ""
    @State private var filters = AnimeFilters()
    @State private var items: [AnimeItem] = []
    @State private var page = 1
    @State private var total = 0
    @State private var loading = false
    @State private var loadingMore = false
    @State private var errorText: String?
    @State private var initialized = false
    @State private var carouselIndex = 0
    @State private var selectedTopCategory = "home"
    @State private var topBarBlurProgress: CGFloat = 0
    @State private var path: [HomeRoute] = []
    @State private var loadedSiteIdentity = ""
    @State private var continueIndex = 0

    @Environment(\.horizontalSizeClass) private var hSize
    private var columns: [GridItem] { animeGridColumns(hSize) }

    private var selectedChannel: AnimeChannel? {
        channels.first { $0.id == selectedChannelID }
    }

    private var currentSiteIdentity: String {
        "\(store.activeSiteKey)|\(store.activeSite?.key ?? "")|\(store.activeSite?.api ?? "")"
    }

    private func resetToActiveSite() {
        Task {
            await MainActor.run {
                channels = []
                selectedChannelID = ""
                items = []
                total = 0
                filters = AnimeFilters()
                selectedTopCategory = "home"
                carouselIndex = 0
                errorText = nil
                loading = true
            }
            await initialLoad()
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { geo in
                let topInset = geo.safeAreaInsets.top
                let barHeight = topBarContentHeight + topInset
                ZStack(alignment: .top) {
                    Color(uiColor: .systemGroupedBackground).ignoresSafeArea(edges: .bottom)
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            if !items.isEmpty { carouselSection(width: geo.size.width) }
                            if !items.isEmpty && !continueWatchingRecords.isEmpty {
                                continueWatchingSection(width: geo.size.width)
                            }
                            content
                                .padding(.horizontal, 16)
                                .padding(.top, items.isEmpty ? barHeight + 12 : 16)
                        }
                        .padding(.bottom, 120)
                        .background(
                            HomeScrollProbe { offset in
                                // UIKit 滚动偏移：顶部为 0，向下浏览时递增
                                let progress = min(max((offset - 8) / 56, 0), 1)
                                if abs(progress - topBarBlurProgress) > 0.0005 {
                                    topBarBlurProgress = progress
                                }
                                let compact = offset > 6
                                if compact != dockState.compact {
                                    dockState.compact = compact
                                }
                            }
                            .frame(width: 1, height: 1)
                        )
                    }
                    .refreshable { await reload() }
                    .animeZeroTopContentMargin()
                    .ignoresSafeArea(edges: .top)
                    .frame(height: geo.size.height + topInset)
                    .offset(y: -topInset)

                    topCategoryBar()
                        .zIndex(10)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .search:
                    AnimeSearchView()
                case .detail(let item):
                    AnimeDetailView(item: item)
                case .resume(let item):
                    AnimeDetailView(item: item, autoResume: true)
                }
            }
        }
        .task {
            if !initialized {
                initialized = true
                await initialLoad()
            }
        }
        .onChange(of: store.activeSiteKey) { _ in
            resetToActiveSite()
        }
        .onReceive(store.$subscriptions) { _ in
            guard initialized, !loading, currentSiteIdentity != loadedSiteIdentity else { return }
            resetToActiveSite()
        }
        .onReceive(NotificationCenter.default.publisher(for: AnimeDeepLinkCenter.openDetailNotification)) { _ in
            openPendingDeepLink()
        }
        .onChange(of: path) { newValue in
            if newValue.isEmpty { AnimeTabBarFix.forceVisible() }
            else if newValue.last == .search { AnimeTabBarFix.forceHidden() }
        }
        .onAppear {
            openPendingDeepLink()
            if path.isEmpty { AnimeTabBarFix.forceVisible() }
        }
    }

    private func openPendingDeepLink() {
        if let item = AnimeDeepLinkCenter.shared.consumePending() {
            path = [.detail(item)]
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Spacer(minLength: 0)
            Button {
                path.append(.search)
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(AnimeFont.s(size: 16, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                    .frame(width: 38, height: 38)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassCompat(in: .circle)
            .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 5)
        }
        .padding(.top, 4)
    }

    // MARK: 顶部分类导航（横向滚动一级菜单 + 搜索）

    private var orderedChannels: [AnimeChannel] {
        let keywords: [[String]] = [
            ["电影"],
            ["电视剧", "剧集", "连续剧"],
            ["节目", "综艺"],
            ["动漫", "卡通"]
        ]
        var result: [AnimeChannel] = []
        for group in keywords {
            if let hit = channels.first(where: { ch in
                !result.contains(where: { $0.id == ch.id }) && group.contains(where: { ch.name.contains($0) })
            }) {
                result.append(hit)
            }
        }
        for ch in channels where !result.contains(where: { $0.id == ch.id }) {
            result.append(ch)
        }
        return result
    }

    private func categoryDisplayName(_ name: String) -> String {
        if name.contains("综艺") { return LCategory("节目") }
        if name.contains("剧集") || name.contains("连续剧") { return LCategory("电视剧") }
        return LCategory(name)
    }

    private func topCategoryButton(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(AnimeFont.s(size: 14, weight: active ? .bold : .medium))
                .foregroundStyle(active ? .white : Color.white.opacity(0.55))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(active ? Color.white.opacity(0.16) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private let topBarContentHeight: CGFloat = 44

    private func topCategoryBar() -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(uiImage: UIImage(named: "logo.png") ?? UIImage(contentsOfFile: Bundle.main.path(forResource: "logo", ofType: "png") ?? "") ?? UIImage())
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .shadow(color: Color.black.opacity(0.30), radius: 3, x: 0, y: 2)
                    .accessibilityHidden(true)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        topCategoryButton(title: L("首页"), active: selectedTopCategory == "home") {
                            guard selectedTopCategory != "home" else { return }
                            selectedTopCategory = "home"
                            selectedChannelID = channels.first?.id ?? ""
                            filters = AnimeFilters()
                            filters.sort = "time"
                            carouselIndex = 0
                            Task { await reload() }
                        }
                        ForEach(orderedChannels) { ch in
                            topCategoryButton(title: categoryDisplayName(ch.name), active: selectedTopCategory == ch.id) {
                                guard selectedTopCategory != ch.id else { return }
                                selectedTopCategory = ch.id
                                selectedChannelID = ch.id
                                filters = AnimeFilters()
                                carouselIndex = 0
                                Task { await reload() }
                            }
                        }
                    }
                    .padding(.vertical, 5)
                }

                Button {
                    path.append(.search)
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(AnimeFont.s(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassCompat(in: .circle)
                .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 5)
            }
            .padding(.horizontal, 12)
            .frame(height: topBarContentHeight)
        }
        .frame(maxWidth: .infinity)
        .background {
            AnimeTopBlurView(progress: topBarBlurProgress)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(edges: .top)
        }
        .animation(.easeOut(duration: 0.08), value: topBarBlurProgress)
        // 维吾尔语 RTL 下保持 Logo 在左、分类与搜索在右
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: 首页轮播（当前源前 5 部最新影片）

    private var carouselItems: [AnimeItem] { Array(items.prefix(5)) }

    // MARK: 继续观看（本地播放历史，过滤音乐记录）

    private var continueWatchingRecords: [WatchRecord] {
        Array(library.history.filter { rec in
            rec.play != "netease" && rec.play != "kuwo"
                && !rec.animeId.hasPrefix("netease-")
                && rec.siteKey != "netease" && rec.siteKey != "kuwo"
                && !rec.sourceName.contains("酷我") && !rec.sourceName.contains("网易云")
        }.prefix(7))
    }

    private func openContinueWatch(_ rec: WatchRecord) {
        let item = AnimeItem(id: rec.animeId,
                             name: rec.name,
                             pic: rec.pic,
                             remark: "",
                             year: "",
                             area: "",
                             siteSubID: rec.siteSubID ?? "",
                             siteKey: rec.siteKey ?? "",
                             siteName: rec.siteName ?? "")
        path.append(.resume(item))
    }

    private func continueWatchingSection(width: CGFloat) -> some View {
        let records = continueWatchingRecords
        let cardWidth = max(260, width - 32)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(AnimeColor.blue)
                    .frame(width: 4, height: 16)
                Text(L("上次观看"))
                    .font(AnimeFont.s(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)

            TabView(selection: $continueIndex) {
                ForEach(Array(records.enumerated()), id: \.element.id) { index, rec in
                    ContinueWatchingCard(record: rec, cardWidth: cardWidth) {
                        openContinueWatch(rec)
                    }
                    .padding(.horizontal, 16)
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(width: width, height: 112)
            .padding(.top, 10)

            HStack(spacing: 6) {
                ForEach(records.indices, id: \.self) { i in
                    Capsule()
                        .fill(i == continueIndex ? Color.white : Color.white.opacity(0.32))
                        .frame(width: i == continueIndex ? 20 : 6, height: 6)
                        .animation(.easeInOut(duration: 0.2), value: continueIndex)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
        }
        .padding(.top, 16)
        .padding(.bottom, 16)
        .frame(width: width, alignment: .leading)
        .background(Color.black)
        .onChange(of: records.count) { newCount in
            if continueIndex >= newCount { continueIndex = 0 }
        }
    }

    private func bannerHeight(for width: CGFloat) -> CGFloat {
        max(560, width * 1.47)
    }

    private func carouselSection(width: CGFloat) -> some View {
        let height = bannerHeight(for: width)
        return ZStack(alignment: .bottom) {
            TabView(selection: $carouselIndex) {
                ForEach(Array(carouselItems.enumerated()), id: \.element.id) { index, item in
                    HomeCarouselSlide(item: item, width: width, height: height, onWatch: {
                        path.append(.detail(item))
                    }, onDetail: {
                        path.append(.detail(item))
                    })
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(width: width, height: height)
            .clipped()
            .task(id: carouselItems.map(\.id).joined(separator: "|")) {
                guard carouselItems.count > 1 else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                    if Task.isCancelled { break }
                    await MainActor.run {
                        withAnimation(.easeInOut(duration: 0.45)) {
                            carouselIndex = (carouselIndex + 1) % max(1, carouselItems.count)
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                ForEach(0..<carouselItems.count, id: \.self) { i in
                    Capsule()
                        .fill(i == carouselIndex ? Color.white : Color.white.opacity(0.32))
                        .frame(width: i == carouselIndex ? 20 : 6, height: 6)
                        .animation(.easeInOut(duration: 0.2), value: carouselIndex)
                }
            }
            .padding(.bottom, 14)
        }
        .frame(width: width, height: height)
    }

    private var sourceBar: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(store.subscriptions) { sub in
                    Section(sub.name) {
                        ForEach(sub.sites) { site in
                            Button {
                                guard !store.isActive(sub: sub, site: site) else { return }
                                store.select(sub: sub, site: site)
                            } label: {
                                if store.isActive(sub: sub, site: site) {
                                    Label(site.name, systemImage: "checkmark")
                                } else {
                                    Text(site.name)
                                }
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(AnimeFont.s(size: 11, weight: .semibold))
                    Text(store.activeSiteName)
                        .font(AnimeFont.s(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(AnimeFont.s(size: 9, weight: .bold))
                }
                .foregroundStyle(AnimeColor.blue)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(AnimeColor.blue.opacity(0.12), in: Capsule())
            }

            Text(L("切换源"))
                .font(AnimeFont.s(size: 11))
                .foregroundStyle(Color.primary.opacity(0.4))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var channelBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(channels) { ch in
                    let active = ch.id == selectedChannelID
                    Button {
                        guard !active else { return }
                        selectedChannelID = ch.id
                        filters = AnimeFilters()
                        Task { await reload() }
                    } label: {
                        Text(LCategory(ch.name))
                            .font(AnimeFont.s(size: 13.5, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? .white : Color.primary.opacity(0.72))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(active ? AnimeColor.blue : Color.primary.opacity(0.06), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterMenu(title: L("类型"), current: filters.type, options: selectedChannel?.types ?? []) { value in
                    filters.type = value
                    Task { await reload() }
                }
                filterMenu(title: L("地区"), current: filters.area, options: selectedChannel?.areas ?? []) { value in
                    filters.area = value
                    Task { await reload() }
                }
                filterMenu(title: L("年份"), current: filters.year, options: selectedChannel?.years ?? []) { value in
                    filters.year = value
                    Task { await reload() }
                }
                Menu {
                    Button(L("综合")) { setSort("default") }
                    Button(L("最新")) { setSort("time") }
                    Button(L("最热")) { setSort("hits") }
                    Button(L("评分")) { setSort("score") }
                } label: {
                    filterChip(text: sortTitle(filters.sort), active: filters.sort != "default")
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func setSort(_ value: String) {
        filters.sort = value
        Task { await reload() }
    }

    private func sortTitle(_ value: String) -> String {
        switch value {
        case "time": return L("最新")
        case "hits": return L("最热")
        case "score": return L("评分")
        default: return L("综合")
        }
    }

    private func filterMenu(title: String, current: String, options: [String], onSelect: @escaping (String) -> Void) -> some View {
        Menu {
            Button(L("全部")) { onSelect("") }
            ForEach(options.prefix(60), id: \.self) { option in
                Button(option) { onSelect(option) }
            }
        } label: {
            filterChip(text: current.isEmpty ? title : current, active: !current.isEmpty)
        }
    }

    private func filterChip(text: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Text(text)
                .font(AnimeFont.s(size: 12.5, weight: active ? .semibold : .medium))
            Image(systemName: "chevron.down")
                .font(AnimeFont.s(size: 8, weight: .bold))
        }
        .foregroundStyle(active ? AnimeColor.blue : Color.primary.opacity(0.6))
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(active ? AnimeColor.blue.opacity(0.12) : Color.primary.opacity(0.055), in: Capsule())
    }

    private var sourceHint: String? {
        guard let site = ContentService.activeSite, !site.isBuiltin else { return nil }
        switch site.kindLabel {
        case "JS":
            return "已启用内置 drpy2 / JavaScriptCore 规则引擎执行 JS 源；上方是规则返回的具体错误，可在「订阅管理」切换其它 JS / API / JSON 源。"
        case "JAR":
            return "该源使用 Android TVBox Spider JAR / DEX（csp_ 类），不是 JS 规则；iOS 无法直接运行 JVM/DEX 字节码。请在「订阅管理」选择 JS、API 或 JSON 类型源。"
        case "PY":
            return "该源是 Python（.py）爬虫，当前客户端不执行 Python 脚本；请切换 JS / API / JSON 类型源。"
        default:
            return "可切换其它源，或在「设置 → 订阅管理」里切回内置 Greasy TV 源。"
        }
    }

    @ViewBuilder
    private var content: some View {
        if let errorText, items.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "wifi.exclamationmark")
                    .font(AnimeFont.s(size: 34, weight: .light))
                    .foregroundStyle(Color.primary.opacity(0.3))
                Text("当前源无法加载内容")
                    .font(AnimeFont.s(size: 14, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.75))
                Text(errorText)
                    .font(AnimeFont.s(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.6))
                    .multilineTextAlignment(.center)
                if let sourceHint {
                    Text(sourceHint)
                        .font(AnimeFont.s(size: 11.5))
                        .foregroundStyle(Color.primary.opacity(0.42))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                }
                AnimeMainButton(title: "重新加载", icon: "arrow.clockwise") {
                    Task { await initialLoad() }
                }
                .frame(width: 150)
            }
            .padding(.top, 50)
            .padding(.horizontal, 16)
        } else if loading && items.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                Text(L("正在加载…"))
                    .font(AnimeFont.s(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }
            .padding(.top, 70)
        } else if items.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "film")
                    .font(AnimeFont.s(size: 34, weight: .light))
                    .foregroundStyle(Color.primary.opacity(0.25))
                Text(L("这个分类暂时没有内容"))
                    .font(AnimeFont.s(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }
            .padding(.top, 60)
        } else {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(items) { item in
                    NavigationLink(value: HomeRoute.detail(item)) {
                        AnimeGridCard(item: item)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if item.id == items.last?.id { loadMoreIfNeeded() }
                    }
                }
            }

            if loadingMore {
                ProgressView().padding(.vertical, 12)
            } else if items.count >= total && total > 0 {
                Text("已经到底啦 · 共 \(total) 部")
                    .font(AnimeFont.s(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.35))
                    .padding(.vertical, 10)
            }
        }
    }

    // MARK: 数据

    private func initialLoad() async {
        await MainActor.run { loading = true; errorText = nil }
        do {
            let list = try await ContentService.categories()
            await MainActor.run {
                channels = list
                if selectedChannelID.isEmpty { selectedChannelID = list.first?.id ?? "" }
                // 首页轮播取当前源前五部最新影片
                filters = AnimeFilters()
                filters.sort = "time"
                selectedTopCategory = "home"
                carouselIndex = 0
            }
            if selectedChannelID.isEmpty {
                await MainActor.run { loading = false; errorText = "没有获取到分类" }
                return
            }
            await reload()
        } catch {
            await MainActor.run {
                loading = false
                errorText = error.localizedDescription
            }
        }
    }

    private func reload() async {
        let channel = selectedChannelID
        guard !channel.isEmpty else { return }
        let siteIdentity = currentSiteIdentity
        await MainActor.run {
            loading = true
            errorText = nil
            loadedSiteIdentity = siteIdentity
        }
        do {
            let result = try await ContentService.videos(channel: channel, page: 1, filters: filters)
            let site = ContentService.activeSite
            await MainActor.run {
                items = result.items
                total = result.total
                page = 1
                loading = false
                errorText = nil
                if carouselIndex >= max(1, min(5, result.items.count)) { carouselIndex = 0 }
            }
            if currentSiteIdentity != siteIdentity {
                resetToActiveSite()
                return
            }
            await enrichBannerMetadata(site: site)
        } catch {
            await MainActor.run {
                loading = false
                errorText = error.localizedDescription
            }
            if currentSiteIdentity != siteIdentity {
                resetToActiveSite()
            }
        }
    }

    /// Banner 前五部影片若缺少年份/地区/评分，按详情接口并发补全（兼容 Basbas、旺旺等列表信息较少的源）
    private func enrichBannerMetadata(site: TVBoxSite?) async {
        let snapshot = Array(items.prefix(5))
        guard !snapshot.isEmpty else { return }
        let updates = await withTaskGroup(of: (Int, AnimeItem)?.self) { group -> [(Int, AnimeItem)] in
            for (index, item) in snapshot.enumerated() {
                if !item.year.isEmpty && !item.area.isEmpty && !item.score.isEmpty { continue }
                group.addTask {
                    guard let d = try? await ContentService.detail(id: item.id, site: site) else { return nil }
                    var x = item
                    if x.year.isEmpty { x.year = d.year }
                    if x.area.isEmpty { x.area = d.area }
                    if x.score.isEmpty { x.score = d.score }
                    if x.remark.isEmpty { x.remark = d.remark }
                    return (index, x)
                }
            }
            var out: [(Int, AnimeItem)] = []
            for await update in group {
                if let update { out.append(update) }
            }
            return out
        }
        guard !updates.isEmpty else { return }
        await MainActor.run {
            for (index, updated) in updates where index < items.count && items[index].id == updated.id {
                items[index] = updated
            }
        }
    }

    private func loadMoreIfNeeded() {
        guard !loadingMore, !loading, items.count < total else { return }
        loadingMore = true
        let channel = selectedChannelID
        let nextPage = page + 1
        let currentFilters = filters
        Task {
            do {
                let result = try await ContentService.videos(channel: channel, page: nextPage, filters: currentFilters)
                await MainActor.run {
                    let existing = Set(items.map { $0.id })
                    let fresh = result.items.filter { !existing.contains($0.id) }
                    items.append(contentsOf: fresh)
                    total = max(total, result.total)
                    page = nextPage
                    loadingMore = false
                    if fresh.isEmpty { total = items.count }
                }
            } catch {
                await MainActor.run { loadingMore = false }
            }
        }
    }
}

// MARK: - 继续观看横向卡片

struct ContinueWatchingCard: View {
    let record: WatchRecord
    let cardWidth: CGFloat
    let onContinue: () -> Void

    private var episodeLabel: String {
        "\(String(format: L("看到第 %d 集"), record.episode + 1)) · \(record.residualText)"
    }

    var body: some View {
        HStack(spacing: 12) {
            AnimeImage(urlString: record.pic, corner: 10)
                .frame(width: 66, height: 88)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
                }

            VStack(alignment: .leading, spacing: 5) {
                Text(record.name)
                    .font(AnimeFont.s(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(episodeLabel)
                    .font(AnimeFont.s(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.58))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 4)

            Button(action: onContinue) {
                Text(L("继续播放"))
                    .font(AnimeFont.s(size: 13.5, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 15)
                    .frame(height: 38)
                    .background(AnimeColor.blue, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .frame(width: cardWidth, height: 112)
        .background(Color(red: 0.11, green: 0.11, blue: 0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        }
    }
}

// MARK: - 首页轮播卡片

// MARK: - 首页全屏轮播 Banner

struct HomeCarouselSlide: View {
    let item: AnimeItem
    let width: CGFloat
    let height: CGFloat
    let onWatch: () -> Void
    let onDetail: () -> Void
    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @State private var image: UIImage?

    private var meta: [String] {
        var parts: [String] = []
        if !item.year.isEmpty { parts.append(item.year) }
        if !item.area.isEmpty { parts.append(item.area) }
        if !item.remark.isEmpty { parts.append(item.remark) }
        if !item.score.isEmpty { parts.append("\(L("评分")) \(item.score)") }
        return parts
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(uiColor: .systemGroupedBackground)

            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(colors: [AnimeColor.blue.opacity(0.55), Color(red: 0.04, green: 0.08, blue: 0.20)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .frame(width: width, height: height, alignment: .top)
            .clipped()

            // 底部由透明自然渐变到系统内容区背景色，与下方内容区无缝衔接
            LinearGradient(
                stops: [
                    .init(color: Color.clear, location: 0.0),
                    .init(color: Color.black.opacity(0.22), location: 0.30),
                    .init(color: Color.black.opacity(0.62), location: 0.56),
                    .init(color: Color.black.opacity(0.92), location: 0.78),
                    .init(color: Color.black.opacity(0.97), location: 0.90),
                    .init(color: Color(uiColor: .systemGroupedBackground), location: 1.0)
                ],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: height * 0.78)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .allowsHitTesting(false)

            VStack(spacing: 11) {
                Text(item.name)
                    .font(AnimeFont.movieTitle(item.name, size: 26))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .shadow(color: .black.opacity(0.55), radius: 10, x: 0, y: 3)
                    .padding(.horizontal, 4)

                HStack(spacing: 8) {
                    if !meta.isEmpty {
                        Text(meta.joined(separator: " · "))
                            .font(AnimeFont.s(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(1)
                    }
                    Text(L("配音"))
                        .font(AnimeFont.s(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }
                .padding(.horizontal, 12)

                HStack(spacing: 18) {
                    // 左：收藏（透明背景，白色线性加号 + 文字）
                    Button {
                        let wasFavorite = library.isFavorite(item.id)
                        library.toggleFavorite(item)
                        toast.show(wasFavorite ? L("已取消收藏") : L("已加入收藏"))
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: library.isFavorite(item.id) ? "checkmark" : "plus")
                                .font(AnimeFont.s(size: 15, weight: .bold))
                            Text(L("收藏"))
                                .font(AnimeFont.s(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(minWidth: 54)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                        .shadow(color: .black.opacity(0.45), radius: 5, x: 0, y: 2)
                    }
                    .buttonStyle(PressableButtonStyle())

                    // 中：播放（白色圆角胶囊）
                    Button(action: onWatch) {
                        HStack(spacing: 7) {
                            Image(systemName: "play.fill")
                                .font(AnimeFont.s(size: 14, weight: .bold))
                            Text(L("观看"))
                                .font(AnimeFont.s(size: 15, weight: .bold))
                        }
                        .foregroundStyle(Color.black)
                        .frame(width: 142, height: 46)
                        .background(Color.white, in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
                        }
                        .shadow(color: Color.black.opacity(0.35), radius: 12, x: 0, y: 6)
                    }
                    .buttonStyle(PressableButtonStyle())

                    // 右：详细（透明背景，白色线性信息图标 + 文字）
                    Button(action: onDetail) {
                        VStack(spacing: 3) {
                            Image(systemName: "info.circle")
                                .font(AnimeFont.s(size: 16, weight: .semibold))
                            Text(L("详细"))
                                .font(AnimeFont.s(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(minWidth: 54)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                        .shadow(color: .black.opacity(0.45), radius: 5, x: 0, y: 2)
                    }
                    .buttonStyle(PressableButtonStyle())
                }
                .padding(.top, 2)
                .environment(\.layoutDirection, .leftToRight)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 44)
        }
        .frame(width: width, height: height)
        .clipped()
        .task(id: item.pic) {
            if let cached = AnimeImageLoader.shared.cached(item.pic) {
                image = cached
                return
            }
            image = await AnimeImageLoader.shared.load(item.pic, maxPixel: 1200)
        }
    }

}

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .opacity(configuration.isPressed ? 0.78 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - 卡片

struct AnimeGridCard: View {
    let item: AnimeItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                AnimeImage(urlString: item.pic, corner: 11)
                if !item.remark.isEmpty {
                    Text(item.remark)
                        .font(AnimeFont.s(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.6), in: Capsule())
                        .padding(5)
                }
            }
            Text(item.name)
                .font(AnimeFont.s(size: 12, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.92))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 30, alignment: .top)
            HStack(spacing: 4) {
                if !item.year.isEmpty { Text(item.year) }
                if !item.year.isEmpty && !item.area.isEmpty { Text("·") }
                if !item.area.isEmpty { Text(item.area) }
            }
            .font(AnimeFont.s(size: 9.5))
            .foregroundStyle(Color.primary.opacity(0.4))
            .lineLimit(1)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - 搜索

struct AnimeSearchView: View {
    @State private var query = ""
    @State private var groups: [GlobalSearchGroup] = []
    @State private var selectedGroupID: String? = nil
    @State private var searchHistory: [String] = AnimeSearchHistory.list()
    @State private var page = 1
    @State private var loading = false
    @State private var loadingMore = false
    @State private var searched = false
    @State private var hasMore = true
    @State private var skippedCount = 0
    @State private var failedCount = 0
    @State private var errorText: String?
    @State private var chromeToken = UUID().uuidString
    @State private var searchToken = 0

    @Environment(\.horizontalSizeClass) private var hSize
    private var columns: [GridItem] { animeGridColumns(hSize) }

    private var nonEmptyGroups: [GlobalSearchGroup] {
        groups.filter { !$0.items.isEmpty }
    }

    private var totalResults: Int {
        nonEmptyGroups.reduce(0) { $0 + $1.items.count }
    }

    private var displayGroups: [GlobalSearchGroup] {
        if let selectedGroupID, let hit = nonEmptyGroups.first(where: { $0.id == selectedGroupID }) {
            return [hit]
        }
        return nonEmptyGroups
    }

    var body: some View {
        ZStack {
            AnimeBackground()
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 12) {
                    searchBar
                    content
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 80)
            }
        }
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear { AppChromeState.shared.hideDock(chromeToken) }
        .onDisappear { AppChromeState.shared.showDock(chromeToken) }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(AnimeFont.s(size: 14, weight: .semibold))
                .foregroundStyle(AnimeColor.blue)
            TextField("搜索动漫名称（聚合全部源）", text: $query)
                .font(AnimeFont.s(size: 14))
                .foregroundStyle(Color.primary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { startSearch() }
            if !query.isEmpty {
                Button {
                    query = ""
                    resetSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.primary.opacity(0.3))
                }
                .buttonStyle(.plain)
            }
            Button {
                startSearch()
            } label: {
                Text(L("搜索"))
                    .font(AnimeFont.s(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var content: some View {
        if loading {
            VStack(spacing: 12) {
                ProgressView()
                Text("正在并发搜索全部源…")
                    .font(AnimeFont.s(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }
            .padding(.top, 70)
        } else if !searched {
            searchHistorySection
        } else if nonEmptyGroups.isEmpty {
            if let errorText {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(AnimeFont.s(size: 28))
                        .foregroundStyle(AnimeColor.orange)
                    Text(errorText)
                        .font(AnimeFont.s(size: 13))
                        .foregroundStyle(Color.primary.opacity(0.6))
                        .multilineTextAlignment(.center)
                    AnimeMainButton(title: "重试", icon: "arrow.clockwise") { startSearch() }
                        .frame(width: 130)
                }
                .padding(.top, 50)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "film")
                        .font(AnimeFont.s(size: 34, weight: .light))
                        .foregroundStyle(Color.primary.opacity(0.25))
                    Text(L("没有找到相关动漫"))
                        .font(AnimeFont.s(size: 13))
                        .foregroundStyle(Color.primary.opacity(0.45))
                    if skippedCount > 0 {
                        Text("已跳过 \(skippedCount) 个不支持的 JAR / PY 源")
                            .font(AnimeFont.s(size: 11.5))
                            .foregroundStyle(Color.primary.opacity(0.35))
                    }
                }
                .padding(.top, 70)
            }
        } else {
            summaryBar
            sourceFilterChips
            ForEach(displayGroups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text(group.siteName)
                            .font(AnimeFont.s(size: 14, weight: .bold))
                            .foregroundStyle(Color.primary.opacity(0.88))
                            .lineLimit(1)
                        if group.kind != "BUILTIN" {
                            AnimeTag(text: group.kind, color: group.kind == "JS" ? AnimeColor.orange : AnimeColor.blue)
                        }
                        Spacer()
                        Text("\(group.items.count) 条")
                            .font(AnimeFont.s(size: 11.5))
                            .foregroundStyle(Color.primary.opacity(0.4))
                    }
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(group.items) { item in
                            NavigationLink(value: HomeRoute.detail(item)) {
                                AnimeGridCard(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.bottom, 4)
            }
            if hasMore {
                Button {
                    loadMore()
                } label: {
                    HStack(spacing: 6) {
                        if loadingMore { ProgressView().scaleEffect(0.8) }
                        Text(loadingMore ? "正在加载更多…" : "加载更多结果")
                            .font(AnimeFont.s(size: 13, weight: .semibold))
                            .foregroundStyle(AnimeColor.blue)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(AnimeColor.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(loadingMore)
                .padding(.top, 4)
            }
        }
    }

    private var summaryBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(AnimeFont.s(size: 11, weight: .semibold))
                .foregroundStyle(AnimeColor.blue)
            Text("聚合 \(nonEmptyGroups.count) 个源 · \(totalResults) 条结果")
                .font(AnimeFont.s(size: 12, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.55))
            Spacer()
            if failedCount > 0 {
                Text("失败 \(failedCount) 个源")
                    .font(AnimeFont.s(size: 10.5))
                    .foregroundStyle(AnimeColor.orange.opacity(0.75))
            } else if skippedCount > 0 {
                Text("跳过 \(skippedCount) 个 JAR/PY 源")
                    .font(AnimeFont.s(size: 10.5))
                    .foregroundStyle(Color.primary.opacity(0.35))
            }
        }
        .padding(.top, 2)
    }

    private var sourceFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: "全部 \(totalResults)", active: selectedGroupID == nil) {
                    selectedGroupID = nil
                }
                ForEach(nonEmptyGroups) { group in
                    filterChip(title: "\(group.siteName) \(group.items.count)", active: selectedGroupID == group.id) {
                        selectedGroupID = selectedGroupID == group.id ? nil : group.id
                    }
                }
            }
            .padding(.vertical, 1)
        }
    }

    private func filterChip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(AnimeFont.s(size: 12, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? .white : Color.primary.opacity(0.68))
                .lineLimit(1)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(active ? Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0) : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var searchHistorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L("搜索历史"), systemImage: "clock.arrow.circlepath")
                    .font(AnimeFont.s(size: 13, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                Spacer()
                if !searchHistory.isEmpty {
                    Button(L("清除")) {
                        AnimeSearchHistory.clear()
                        searchHistory = []
                    }
                    .font(AnimeFont.s(size: 12, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.5))
                    .buttonStyle(.plain)
                }
            }

            if searchHistory.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(AnimeFont.s(size: 36, weight: .light))
                        .foregroundStyle(Color.primary.opacity(0.28))
                    Text(L("输入片名开始搜索，比如「进击的巨人」"))
                        .font(AnimeFont.s(size: 13))
                        .foregroundStyle(Color.primary.opacity(0.45))
                    Text("会同时搜索内置源与所有已添加的可用 TVBox 源")
                        .font(AnimeFont.s(size: 11.5))
                        .foregroundStyle(Color.primary.opacity(0.32))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 50)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(Array(searchHistory.enumerated()), id: \.offset) { _, word in
                        Button {
                            query = word
                            startSearch()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "clock")
                                    .font(AnimeFont.s(size: 10, weight: .medium))
                                    .foregroundStyle(Color.primary.opacity(0.35))
                                Text(word)
                                    .font(AnimeFont.s(size: 12.5))
                                    .foregroundStyle(Color.primary.opacity(0.8))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                AnimeSearchHistory.remove(word)
                                searchHistory = AnimeSearchHistory.list()
                            } label: {
                                Label(L("删除"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, 6)
    }

    private func resetSearch() {
        searchToken += 1
        groups = []
        selectedGroupID = nil
        searched = false
        errorText = nil
        page = 1
        hasMore = true
        skippedCount = 0
        failedCount = 0
    }

    private func startSearch() {
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        AnimeSearchHistory.add(key)
        searchHistory = AnimeSearchHistory.list()
        hideKeyboard()
        loading = true
        searched = true
        errorText = nil
        groups = []
        selectedGroupID = nil
        page = 1
        hasMore = true
        searchToken += 1
        let token = searchToken
        Task {
            let result = await ContentService.aggregateSearch(key: key, page: 1) { partial in
                guard token == searchToken else { return }
                groups = partial.groups
                skippedCount = partial.skipped
                failedCount = partial.failed
                if partial.groups.contains(where: { !$0.items.isEmpty }) {
                    loading = false
                }
            }
            await MainActor.run {
                guard token == searchToken else { return }
                groups = result.groups
                skippedCount = result.skipped
                failedCount = result.failed
                loading = false
                if result.groups.allSatisfy({ $0.items.isEmpty }) {
                    let reasons = result.groups.compactMap { $0.error }
                    errorText = reasons.isEmpty ? nil : reasons.prefix(2).joined(separator: "\n")
                    hasMore = false
                } else {
                    hasMore = true
                }
            }
        }
    }

    private func loadMore() {
        guard !loadingMore, searched, hasMore else { return }
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        loadingMore = true
        let nextPage = page + 1
        Task {
            let result = await ContentService.aggregateSearch(key: key, page: nextPage)
            await MainActor.run {
                var added = false
                for group in result.groups where !group.items.isEmpty {
                    if let idx = groups.firstIndex(where: { $0.id == group.id }) {
                        let existing = Set(groups[idx].items.map { $0.id })
                        let fresh = group.items.filter { !existing.contains($0.id) }
                        if !fresh.isEmpty {
                            groups[idx].items.append(contentsOf: fresh)
                            added = true
                        }
                    } else {
                        groups.append(group)
                        added = true
                    }
                }
                page = added ? nextPage : page
                hasMore = added
                loadingMore = false
                skippedCount = max(skippedCount, result.skipped)
            }
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
