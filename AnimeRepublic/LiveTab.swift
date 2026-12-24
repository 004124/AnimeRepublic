import SwiftUI

struct LiveChannel: Identifiable, Hashable {
    let id: String
    let name: String
    let url: String
    let group: String
}

enum LiveService {
    static func load(source: TVBoxLive) async throws -> [LiveChannel] {
        guard let url = URL(string: source.url) else { throw AnimeError.message("直播源地址无效") }
        var agents: [String] = []
        if !source.ua.isEmpty { agents.append(source.ua) }
        agents.append(contentsOf: [AnimeAPI.tvboxUA, AnimeAPI.tvboxDalvikUA, AnimeAPI.ua])
        var lastError: Error = AnimeError.message("直播源加载失败")
        for ua in agents {
            var request = URLRequest(url: url)
            request.timeoutInterval = 16
            request.setValue(ua, forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                    lastError = AnimeError.message("直播源返回 HTTP \(http.statusCode)")
                    continue
                }
                let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                let list = parse(text: text)
                if !list.isEmpty { return list }
                // 网页形式的直播源导航页：尝试提取页面中的 m3u/m3u8/txt 链接
                if text.lowercased().contains("<html") || text.lowercased().contains("<!doctype") {
                    if let link = firstPlaylistLink(in: text, base: url), let second = try? await loadText(link, ua: ua) {
                        let subList = parse(text: second)
                        if !subList.isEmpty { return subList }
                    }
                }
                lastError = AnimeError.message("没有解析到直播频道（内容不是有效的 m3u / m3u8 / TVBox txt 直播源）")
            } catch {
                lastError = AnimeError.message("直播源加载失败：\(error.localizedDescription)")
            }
        }
        throw lastError
    }

    private static func loadText(_ url: URL, ua: String) async throws -> String {
        var request = URLRequest(url: url)
        request.timeoutInterval = 16
        request.setValue(ua.isEmpty ? AnimeAPI.ua : ua, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    private static func firstPlaylistLink(in html: String, base: URL) -> URL? {
        let pattern = "href=[\"']([^\"']+\\.(?:m3u8?|txt)(?:\\?[^\"']*)?)[\"']"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = html as NSString
        guard let m = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 else { return nil }
        let link = ns.substring(with: m.range(at: 1))
        return URL(string: link, relativeTo: base)?.absoluteURL
    }

    /// 支持 m3u/m3u8 与 TVBox 直播 txt（频道名,地址1#地址2 / 分组,#genre#）
    static func parse(text: String) -> [LiveChannel] {
        var out: [LiveChannel] = []
        if text.contains("#EXTINF") {
            var pendingName = ""
            var pendingGroup = ""
            var pendingLogo = ""
            for raw in text.components(separatedBy: .newlines) {
                let line = raw.trimmingCharacters(in: .whitespaces)
                if line.hasPrefix("#EXTINF") {
                    if let range = line.range(of: "group-title=\"") {
                        let rest = line[range.upperBound...]
                        if let end = rest.firstIndex(of: "\"") { pendingGroup = String(rest[..<end]) }
                    }
                    if let range = line.range(of: "tvg-logo=\"") {
                        let rest = line[range.upperBound...]
                        if let end = rest.firstIndex(of: "\"") { pendingLogo = String(rest[..<end]) }
                    }
                    if let comma = line.lastIndex(of: ",") {
                        pendingName = String(line[line.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
                    } else {
                        pendingName = "频道"
                    }
                } else if line.hasPrefix("#") || line.isEmpty {
                    continue
                } else if line.lowercased().hasPrefix("http") {
                    let name = pendingName.isEmpty ? "频道 \(out.count + 1)" : pendingName
                    out.append(LiveChannel(id: "\(out.count)|\(line)", name: name, url: line, group: pendingGroup.isEmpty ? "直播" : pendingGroup))
                    pendingName = ""
                    pendingGroup = ""
                    pendingLogo = ""
                }
            }
            return out
        }
        // TVBox txt 格式
        var group = "默认"
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let parts = line.components(separatedBy: ",")
            guard parts.count >= 2 else { continue }
            let name = parts[0].trimmingCharacters(in: .whitespaces)
            var rest = parts[1...].joined(separator: ",").trimmingCharacters(in: .whitespaces)
            if rest.contains("#genre#") || name.hasSuffix("#genre#") {
                group = name.replacingOccurrences(of: "#genre#", with: "").trimmingCharacters(in: .whitespaces)
                if group.isEmpty { group = "默认" }
                continue
            }
            rest = rest.replacingOccurrences(of: "#genre#", with: "")
            let urls = rest.components(separatedBy: "#")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.lowercased().hasPrefix("http") || $0.lowercased().hasPrefix("rtmp") || $0.lowercased().hasPrefix("rtsp") }
            for (i, u) in urls.enumerated() {
                let chName = urls.count > 1 ? "\(name) \(i + 1)" : name
                out.append(LiveChannel(id: "\(out.count)|\(u)", name: chName, url: u, group: group))
            }
        }
        return out
    }
}

// MARK: - 直播页

struct AnimeLiveView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var library: AnimeLibrary

    @State private var selected: TVBoxLive?
    @State private var channels: [LiveChannel] = []
    @State private var loading = false
    @State private var errorText: String?
    @State private var query = ""
    @State private var playing: PlayRequest?
    @State private var loadedKey = ""
    @State private var selectedGroup = ""
    @State private var refreshing = false
    @AppStorage("anime.liveLastSource") private var lastLiveSourceKey = ""

    private var sources: [TVBoxLive] { store.allLiveSources() }
    private let channelColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var groups: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for ch in channels where seen.insert(ch.group).inserted { out.append(ch.group) }
        return out
    }

    private var filtered: [LiveChannel] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var list = channels
        if !selectedGroup.isEmpty {
            list = list.filter { $0.group == selectedGroup }
        }
        guard !q.isEmpty else { return list }
        return list.filter { $0.name.lowercased().contains(q) || $0.group.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        header

                        if sources.isEmpty {
                            emptyCard
                        } else {
                            sourceChips
                            searchBar
                            if !groups.isEmpty { groupChips }
                            content
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { await ensureLoaded() }
        .onChange(of: store.subscriptions) { _ in
            Task { await ensureLoaded() }
        }
        .onChange(of: store.liveSubscriptions) { _ in
            Task { await ensureLoaded() }
        }
        .onChange(of: store.remoteLiveSources) { _ in
            Task { await ensureLoaded() }
        }
        .onChange(of: store.remoteUserDisabledSourceKeys) { _ in
            Task { await ensureLoaded() }
        }
        .onChange(of: store.giftCardExpireAt) { _ in
            Task { await ensureLoaded() }
        }
        .onChange(of: store.remoteVIPExpireAt) { _ in
            Task { await ensureLoaded() }
        }
        .fullScreenCover(item: $playing) { req in
            AnimePlayerView(request: req, onClose: { playing = nil })
                .environmentObject(library)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("直播"))
                    .font(AnimeFont.s(size: 26, weight: .heavy))
                    .foregroundStyle(Color.primary)
                Text("直播源 \(sources.count) 个" + (channels.isEmpty ? "" : " · \(channels.count) 个频道"))
                    .font(AnimeFont.s(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }
            Spacer()
            if let selected, !loading {
                Button {
                    Task { await load(selected) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(AnimeFont.s(size: 14, weight: .semibold))
                        .foregroundStyle(AnimeColor.blue)
                        .frame(width: 36, height: 36)
                        .background(AnimeColor.blue.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
    }

    private var emptyCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "tv")
                .font(AnimeFont.s(size: 36, weight: .light))
                .foregroundStyle(Color.primary.opacity(0.3))
            Text(L("暂无直播源"))
                .font(AnimeFont.s(size: 14, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.6))
            Text("在「设置 → 订阅管理」里添加 TVBox 订阅，订阅中的 lives 直播源会显示在这里")
                .font(AnimeFont.s(size: 12))
                .foregroundStyle(Color.primary.opacity(0.45))
                .multilineTextAlignment(.center)
        }
        .padding(.top, 70)
        .padding(.horizontal, 20)
    }

    private var sourceChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(sources) { src in
                    let active = selected?.id == src.id
                    Button {
                        guard !active else { return }
                        selected = src
                        lastLiveSourceKey = src.id
                        selectedGroup = ""
                        Task { await load(src) }
                    } label: {
                        Text(src.name)
                            .font(AnimeFont.s(size: 13, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? .white : Color.primary.opacity(0.72))
                            .lineLimit(1)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(active ? Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0) : Color.primary.opacity(0.06), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(AnimeFont.s(size: 14, weight: .semibold))
                .foregroundStyle(AnimeColor.blue)
            TextField("搜索频道", text: $query)
                .font(AnimeFont.s(size: 14))
                .foregroundStyle(Color.primary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.primary.opacity(0.3))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var groupChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                groupChip(title: "全部", active: selectedGroup.isEmpty) { selectedGroup = "" }
                ForEach(groups, id: \.self) { g in
                    groupChip(title: g, active: selectedGroup == g) { selectedGroup = g }
                }
            }
            .padding(.vertical, 1)
        }
    }

    private func groupChip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(AnimeFont.s(size: 12, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? AnimeColor.blue : Color.primary.opacity(0.65))
                .lineLimit(1)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(active ? AnimeColor.blue.opacity(0.13) : Color.primary.opacity(0.055), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var content: some View {
        if loading {
            VStack(spacing: 12) {
                ProgressView()
                Text(L("正在加载…"))
                    .font(AnimeFont.s(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }
            .padding(.top, 60)
        } else if let errorText {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(AnimeFont.s(size: 28))
                    .foregroundStyle(AnimeColor.orange)
                Text(errorText)
                    .font(AnimeFont.s(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.6))
                    .multilineTextAlignment(.center)
                if let selected {
                    AnimeMainButton(title: L("重试"), icon: "arrow.clockwise") {
                        Task { await load(selected) }
                    }
                    .frame(width: 130)
                }
            }
            .padding(.top, 50)
            .padding(.horizontal, 20)
        } else if filtered.isEmpty {
            Text(channels.isEmpty ? L("暂无直播源") : L("没有找到相关动漫"))
                .font(AnimeFont.s(size: 13))
                .foregroundStyle(Color.primary.opacity(0.45))
                .padding(.top, 60)
        } else {
            LazyVGrid(columns: channelColumns, alignment: .leading, spacing: 10) {
                ForEach(filtered) { ch in
                    Button {
                        play(ch)
                    } label: {
                        HStack(alignment: .center, spacing: 9) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(AnimeColor.blue.opacity(0.12))
                                Image(systemName: "play.tv.fill")
                                    .font(AnimeFont.s(size: 13, weight: .semibold))
                                    .foregroundStyle(AnimeColor.blue)
                            }
                            .frame(width: 34, height: 34)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(ch.name)
                                    .font(AnimeFont.s(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.primary.opacity(0.9))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .minimumScaleFactor(0.8)
                                Text(ch.group)
                                    .font(AnimeFont.s(size: 10.5))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ensureLoaded() async {
        guard !sources.isEmpty else {
            await MainActor.run { selected = nil; channels = []; loadedKey = "" }
            return
        }
        if selected == nil || !sources.contains(where: { $0.url == selected?.url }) {
            selected = sources.first(where: { $0.id == lastLiveSourceKey }) ?? sources.first
        }
        let key = "\(sources.count)|\(selected?.url ?? "")"
        if key != loadedKey {
            if let s = selected { await load(s) }
        }
    }

    private func load(_ source: TVBoxLive) async {
        let key = "\(sources.count)|\(source.url)"
        await MainActor.run {
            loading = true
            errorText = nil
            channels = []
        }
        await MainActor.run { selectedGroup = "" }
        do {
            let list = try await LiveService.load(source: source)
            await MainActor.run {
                channels = list
                loading = false
                loadedKey = key
            }
        } catch {
            await MainActor.run {
                loading = false
                errorText = error.localizedDescription
            }
        }
    }

    private func play(_ ch: LiveChannel) {
        let source = AnimeSource(id: "live|\(ch.name)", name: ch.group, play: "live", quality: "",
                                 episodes: [ch.name], directURLs: [ch.url])
        let list = filtered.isEmpty ? channels : filtered
        let refs = list.map { LiveChannelRef(name: $0.name, url: $0.url, group: $0.group) }
        let idx = list.firstIndex(where: { $0.id == ch.id }) ?? 0
        playing = PlayRequest(animeId: "live|\(ch.url)", animeName: ch.name, pic: "",
                              source: source, startIndex: 0, resumePosition: 0,
                              saveHistory: false, isLive: true, liveChannels: refs, liveIndex: idx)
    }
}
