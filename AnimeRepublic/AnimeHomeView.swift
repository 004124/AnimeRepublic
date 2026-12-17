import SwiftUI

// MARK: - 首页路由

enum HomeRoute: Hashable {
    case search
    case detail(AnimeItem)
}

// MARK: - 首页

struct AnimeHomeView: View {
    @EnvironmentObject private var store: SubscriptionStore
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
    @State private var path: [HomeRoute] = []

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    private var selectedChannel: AnimeChannel? {
        channels.first { $0.id == selectedChannelID }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        header
                        sourceBar
                        channelBar
                        if selectedChannel != nil { filterBar }
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
                .refreshable { await reload() }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .search:
                    AnimeSearchView()
                case .detail(let item):
                    AnimeDetailView(item: item)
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
            Task {
                await MainActor.run {
                    channels = []
                    selectedChannelID = ""
                    items = []
                    total = 0
                    filters = AnimeFilters()
                    errorText = nil
                    loading = true
                }
                await initialLoad()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Comic City")
                    .font(AnimeFont.s(size: 26, weight: .heavy))
                    .foregroundStyle(Color.primary)
                Text(L("日漫 · 国漫 · 剧场版 · 在线高清播放"))
                    .font(AnimeFont.s(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }
            Spacer(minLength: 0)
            Button {
                path.append(.search)
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(AnimeFont.s(size: 16, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
                    .frame(width: 38, height: 38)
                    .background(AnimeColor.blue.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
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
                                    Label("\(site.name) · \(site.kindLabel)", systemImage: "checkmark")
                                } else {
                                    Text("\(site.name) · \(site.kindLabel)")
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

            Text("切换源")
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
                        Text(ch.name)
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
                filterMenu(title: "类型", current: filters.type, options: selectedChannel?.types ?? []) { value in
                    filters.type = value
                    Task { await reload() }
                }
                filterMenu(title: "地区", current: filters.area, options: selectedChannel?.areas ?? []) { value in
                    filters.area = value
                    Task { await reload() }
                }
                filterMenu(title: "年份", current: filters.year, options: selectedChannel?.years ?? []) { value in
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
        case "time": return "最新"
        case "hits": return "最热"
        case "score": return "评分"
        default: return "综合"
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
            return "可切换其它源，或在「设置 → 订阅管理」里切回内置 Comic City 源。"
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
        await MainActor.run { loading = true; errorText = nil }
        do {
            let result = try await ContentService.videos(channel: channel, page: 1, filters: filters)
            await MainActor.run {
                items = result.items
                total = result.total
                page = 1
                loading = false
                errorText = nil
            }
        } catch {
            await MainActor.run {
                loading = false
                errorText = error.localizedDescription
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
    @State private var results: [AnimeItem] = []
    @State private var searchHistory: [String] = AnimeSearchHistory.list()
    @State private var page = 1
    @State private var loading = false
    @State private var loadingMore = false
    @State private var searched = false
    @State private var errorText: String?

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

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
                .padding(.bottom, 60)
            }
        }
        .navigationTitle(L("搜索"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(AnimeFont.s(size: 14, weight: .semibold))
                .foregroundStyle(AnimeColor.blue)
            TextField("搜索动漫名称", text: $query)
                .font(AnimeFont.s(size: 14))
                .foregroundStyle(Color.primary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { startSearch() }
            if !query.isEmpty {
                Button {
                    query = ""
                    results = []
                    searched = false
                    errorText = nil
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
                    .background(AnimeColor.blue, in: Capsule())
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
                Text(L("正在搜索…"))
                    .font(AnimeFont.s(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }
            .padding(.top, 70)
        } else if let errorText {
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
        } else if !searched {
            searchHistorySection
        } else if results.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "film")
                    .font(AnimeFont.s(size: 34, weight: .light))
                    .foregroundStyle(Color.primary.opacity(0.25))
                Text(L("没有找到相关动漫"))
                    .font(AnimeFont.s(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }
            .padding(.top, 70)
        } else {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(results) { item in
                    NavigationLink(value: HomeRoute.detail(item)) {
                        AnimeGridCard(item: item)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if item.id == results.last?.id { loadMore() }
                    }
                }
            }
            if loadingMore {
                ProgressView().padding(.vertical, 10)
            }
        }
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

    private func startSearch() {
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        AnimeSearchHistory.add(key)
        searchHistory = AnimeSearchHistory.list()
        hideKeyboard()
        loading = true
        searched = true
        errorText = nil
        page = 1
        Task {
            do {
                let list = try await ContentService.search(key: key, page: 1)
                await MainActor.run {
                    results = list
                    loading = false
                }
            } catch {
                await MainActor.run {
                    loading = false
                    results = []
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func loadMore() {
        guard !loadingMore, !loading else { return }
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        loadingMore = true
        let nextPage = page + 1
        Task {
            do {
                let list = try await ContentService.search(key: key, page: nextPage)
                await MainActor.run {
                    let existing = Set(results.map { $0.id })
                    let fresh = list.filter { !existing.contains($0.id) }
                    results.append(contentsOf: fresh)
                    page = nextPage
                    loadingMore = false
                    if fresh.isEmpty { loadingMore = false }
                }
            } catch {
                await MainActor.run { loadingMore = false }
            }
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
