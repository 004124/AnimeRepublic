import SwiftUI

/// Dock「更多」页：承载来源切换与影片分类（电影 / 电视剧 / 动漫等）
struct AnimeMoreView: View {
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
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        HStack(alignment: .center) {
                            Text(L("发现"))
                                .font(AnimeFont.s(size: 26, weight: .heavy))
                                .foregroundStyle(Color.primary)
                            Spacer()
                            Button { path.append(.search) } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(AnimeFont.s(size: 16, weight: .semibold))
                                    .foregroundStyle(AnimeColor.blue)
                                    .frame(width: 38, height: 38)
                                    .background(AnimeColor.blue.opacity(0.12), in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, 4)

                        sourceBar
                        channelBar
                        if selectedChannel != nil { filterBar }
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
                .refreshable { await initialLoad(force: true) }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .search: AnimeSearchView()
                case .detail(let item): AnimeDetailView(item: item)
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
                            .background(active ? AnimeColor.blue : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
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
        .background(active ? AnimeColor.blue.opacity(0.12) : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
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
                AnimeMainButton(title: "重新加载", icon: "arrow.clockwise") {
                    Task { await initialLoad(force: true) }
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
                            .padding(8)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                            }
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

    private func initialLoad(force: Bool = false) async {
        if loading && !force && !channels.isEmpty { return }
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
