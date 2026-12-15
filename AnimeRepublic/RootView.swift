import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            NavigationStack {
                HomeView()
                    .navigationTitle("漫国动漫")
                    .navigationBarTitleDisplayMode(.large)
            }
            .tabItem { Label("首页", systemImage: "house.fill") }

            NavigationStack {
                SearchView()
                    .navigationTitle("搜索")
                    .navigationBarTitleDisplayMode(.large)
            }
            .tabItem { Label("搜索", systemImage: "magnifyingglass") }

            NavigationStack {
                SettingsView()
                    .navigationTitle("设置")
                    .navigationBarTitleDisplayMode(.large)
            }
            .tabItem { Label("设置", systemImage: "gearshape.fill") }
        }
        .tint(animeAccent)
    }
}

struct HomeView: View {
    @State private var channels: [Channel] = []
    @State private var selectedChannel: Channel? = nil
    @State private var sort = "time"
    @State private var filterType = ""
    @State private var filterArea = ""
    @State private var filterYear = ""
    @State private var items: [VideoItem] = []
    @State private var page = 1
    @State private var total = 0
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMsg: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                channelBar
                if let ch = selectedChannel {
                    filterBar(ch)
                }
                if let err = errorMsg, items.isEmpty {
                    VStack(spacing: 10) {
                        Text(err)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("重新加载") { Task { await reload() } }
                            .buttonStyle(.bordered)
                    }
                    .padding(.top, 40)
                } else if items.isEmpty && isLoading {
                    ProgressView("加载中…")
                        .padding(.top, 60)
                } else if items.isEmpty {
                    Text("暂无内容")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 60)
                } else {
                    VideoGrid(items: items)
                    if total > 0 && items.count < total {
                        ProgressView()
                            .padding(.vertical, 14)
                            .onAppear {
                                Task { await loadMore() }
                            }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationDestination(for: VideoItem.self) { item in
            DetailView(item: item)
        }
        .refreshable {
            await reload()
        }
        .task {
            await initialLoad()
        }
    }

    private var channelBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton(title: "最新", selected: selectedChannel == nil) {
                    if selectedChannel != nil {
                        selectedChannel = nil
                        resetFilters()
                        Task { await reload() }
                    }
                }
                ForEach(channels) { ch in
                    ChipButton(title: ch.name, selected: selectedChannel?.id == ch.id) {
                        selectedChannel = ch
                        resetFilters()
                        Task { await reload() }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func resetFilters() {
        filterType = ""
        filterArea = ""
        filterYear = ""
    }

    private func filterBar(_ ch: Channel) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Button("全部") { filterType = ""; Task { await reload() } }
                    ForEach(ch.types, id: \.self) { t in
                        Button(t) { filterType = t; Task { await reload() } }
                    }
                } label: {
                    filterLabel("类型", filterType)
                }

                if !ch.areas.isEmpty {
                    Menu {
                        Button("全部") { filterArea = ""; Task { await reload() } }
                        ForEach(ch.areas, id: \.self) { a in
                            Button(a) { filterArea = a; Task { await reload() } }
                        }
                    } label: {
                        filterLabel("地区", filterArea)
                    }
                }

                if !ch.years.isEmpty {
                    Menu {
                        Button("全部") { filterYear = ""; Task { await reload() } }
                        ForEach(ch.years.prefix(30), id: \.self) { y in
                            Button(y) { filterYear = y; Task { await reload() } }
                        }
                    } label: {
                        filterLabel("年份", filterYear)
                    }
                }

                Menu {
                    Button("综合") { sort = "default"; Task { await reload() } }
                    Button("最新") { sort = "time"; Task { await reload() } }
                    Button("最热") { sort = "hits"; Task { await reload() } }
                    Button("评分") { sort = "score"; Task { await reload() } }
                } label: {
                    filterLabel("排序", sortName(sort))
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func filterLabel(_ name: String, _ value: String) -> some View {
        HStack(spacing: 3) {
            Text(value.isEmpty ? name : value)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.caption2)
        }
        .font(.subheadline)
        .foregroundStyle(.primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.secondary.opacity(0.13))
        .clipShape(Capsule())
    }

    private func sortName(_ s: String) -> String {
        switch s {
        case "default": return "综合"
        case "hits": return "最热"
        case "score": return "评分"
        default: return "最新"
        }
    }

    @MainActor
    private func initialLoad() async {
        if channels.isEmpty {
            do {
                channels = try await APIClient.shared.fetchChannels()
            } catch {
                // 频道列表加载失败不影响最新列表
            }
        }
        await reload()
    }

    @MainActor
    private func reload() async {
        if isLoading { return }
        isLoading = true
        errorMsg = nil
        page = 1
        do {
            let res = try await APIClient.shared.fetchVideos(
                channel: selectedChannel?.id ?? "",
                page: 1,
                limit: 24,
                type: filterType,
                area: filterArea,
                year: filterYear,
                sort: sort
            )
            items = res.items
            total = res.total
            page = 1
        } catch {
            errorMsg = error.localizedDescription
        }
        isLoading = false
    }

    @MainActor
    private func loadMore() async {
        if isLoading || isLoadingMore { return }
        let pageCount = total > 0 ? (total + 23) / 24 : page + 1
        if page >= pageCount { return }
        isLoadingMore = true
        let next = page + 1
        do {
            let res = try await APIClient.shared.fetchVideos(
                channel: selectedChannel?.id ?? "",
                page: next,
                limit: 24,
                type: filterType,
                area: filterArea,
                year: filterYear,
                sort: sort
            )
            let existing = Set(items.map { $0.id })
            let fresh = res.items.filter { !existing.contains($0.id) }
            items.append(contentsOf: fresh)
            total = res.total
            page = next
        } catch {
            // 加载更多失败时停止自动重试，保底把 page 推进到末页
            if total > 0 {
                page = pageCount
            }
        }
        isLoadingMore = false
    }
}
