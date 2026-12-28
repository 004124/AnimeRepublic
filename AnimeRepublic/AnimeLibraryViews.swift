import SwiftUI
import UIKit
import PhotosUI

enum AnimeDateSection {
    static func title(for timestamp: Double) -> String {
        let date = Date(timeIntervalSince1970: timestamp)
        let cal = Calendar.current
        if cal.isDateInToday(date) { return L("今日") }
        if cal.isDateInYesterday(date) { return L("昨日") }
        let f = DateFormatter()
        f.locale = Locale(identifier: LangStore.isUg ? "ug" : "zh_CN")
        f.dateFormat = cal.isDate(date, equalTo: Date(), toGranularity: .year) ? "M月d日" : "yyyy年M月d日"
        return f.string(from: date)
    }

    static func time(for timestamp: Double) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: LangStore.isUg ? "ug" : "zh_CN")
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: timestamp))
    }
}

// MARK: - 收藏

struct AnimeFavoritesView: View {
    var body: some View {
        NavigationStack {
            AnimeFavoritesList(showsHeader: true)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AnimeItem.self) { item in
                    AnimeDetailView(item: item)
                }
        }
    }
}

/// 收藏列表（可嵌入 Tab 或设置里 push 出来的独立页面）
struct AnimeFavoritesList: View {
    var showsHeader: Bool = true

    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @State private var chromeToken = UUID().uuidString

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    private var favoriteGroups: [(key: Double, title: String, items: [FavAnime])] {
        var order: [Double] = []
        var map: [Double: [FavAnime]] = [:]
        for fav in library.favorites.sorted(by: { $0.addedAt > $1.addedAt }) {
            let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: fav.addedAt)).timeIntervalSince1970
            if map[day] == nil { order.append(day) }
            map[day, default: []].append(fav)
        }
        return order.map { (key: $0, title: AnimeDateSection.title(for: $0), items: map[$0] ?? []) }
    }

    var body: some View {
        ZStack {
            AnimeBackground()
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 12) {
                    if showsHeader {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L("我的收藏"))
                                    .font(AnimeFont.s(size: 26, weight: .heavy))
                                    .foregroundStyle(Color.primary)
                                Text(library.favorites.isEmpty ? "收藏的动漫会出现在这里" : "共 \(library.favorites.count) 部动漫")
                                    .font(AnimeFont.s(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                            }
                            Spacer()
                        }
                        .padding(.top, 4)
                    } else if !library.favorites.isEmpty {
                        Text("共 \(library.favorites.count) 部动漫")
                            .font(AnimeFont.s(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.45))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if library.favorites.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "heart")
                                .font(AnimeFont.s(size: 36, weight: .light))
                                .foregroundStyle(Color.primary.opacity(0.25))
                            Text(L("还没有收藏"))
                                .font(AnimeFont.s(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.55))
                            Text(L("在动漫详情页点「收藏」即可加入"))
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.38))
                        }
                        .padding(.top, 90)
                    } else {
                        ForEach(favoriteGroups, id: \.key) { group in
                            VStack(alignment: .leading, spacing: 9) {
                                HStack {
                                    Text(group.title)
                                        .font(AnimeFont.s(size: 14, weight: .bold))
                                        .foregroundStyle(Color.primary.opacity(0.85))
                                    Spacer()
                                    Text("\(group.items.count) 部")
                                        .font(AnimeFont.s(size: 11))
                                        .foregroundStyle(Color.primary.opacity(0.4))
                                }
                                LazyVGrid(columns: columns, spacing: 14) {
                                    ForEach(group.items) { fav in
                                        ZStack(alignment: .topLeading) {
                                            NavigationLink {
                                                AnimeDetailView(item: fav.item)
                                            } label: {
                                                AnimeGridCard(item: fav.item)
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                library.removeFavorite(fav.id)
                                                toast.show("已取消收藏")
                                            } label: {
                                                Image(systemName: "xmark")
                                                    .font(AnimeFont.s(size: 9, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .frame(width: 22, height: 22)
                                                    .background(Color.black.opacity(0.55), in: Circle())
                                            }
                                            .buttonStyle(.plain)
                                            .padding(6)
                                        }
                                        .overlay(alignment: .bottomLeading) {
                                            Text(AnimeDateSection.time(for: fav.addedAt))
                                                .font(AnimeFont.s(size: 9, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 3)
                                                .background(Color.black.opacity(0.62), in: Capsule())
                                                .padding(6)
                                        }
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                library.removeFavorite(fav.id)
                                                toast.show("已取消收藏")
                                            } label: {
                                                Label(L("取消收藏"), systemImage: "heart.slash")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, showsHeader ? 120 : 40)
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .onAppear { AppChromeState.shared.hideDock(chromeToken) }
        .onDisappear { AppChromeState.shared.showDock(chromeToken) }
    }
}

// MARK: - 历史

struct AnimeHistoryView: View {
    var body: some View {
        NavigationStack {
            AnimeHistoryList(showsHeader: true)
                .toolbar(.hidden, for: .navigationBar)
        }
    }
}

/// 播放历史列表（可嵌入 Tab 或设置里 push 出来的独立页面）
struct AnimeHistoryList: View {
    var showsHeader: Bool = true
    var musicOnly: Bool = false

    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @State private var chromeToken = UUID().uuidString
    @State private var confirmClear = false
    @State private var musicRequest: MusicPlayRequest?
    @State private var openingMusicId: String?

    private var records: [WatchRecord] {
        musicOnly ? library.history.filter { isMusicRecord($0) } : library.history
    }

    private func isMusicRecord(_ rec: WatchRecord) -> Bool {
        rec.play == "kuwo" || rec.play == "netease" || rec.sourceName.contains("酷我") || rec.sourceName.contains("网易云")
    }

    private var recordGroups: [(key: Double, title: String, records: [WatchRecord])] {
        var order: [Double] = []
        var map: [Double: [WatchRecord]] = [:]
        for rec in records.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: rec.updatedAt)).timeIntervalSince1970
            if map[day] == nil { order.append(day) }
            map[day, default: []].append(rec)
        }
        return order.map { (key: $0, title: AnimeDateSection.title(for: $0), records: map[$0] ?? []) }
    }

    var body: some View {
        ZStack {
            AnimeBackground()
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 10) {
                    if showsHeader {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L("播放历史"))
                                    .font(AnimeFont.s(size: 26, weight: .heavy))
                                    .foregroundStyle(Color.primary)
                                Text(records.isEmpty ? (musicOnly ? "听过的歌曲会记录在这里" : "看过的动漫会记录在这里") : "共 \(records.count) 条记录")
                                    .font(AnimeFont.s(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                            }
                            Spacer()
                            if !musicOnly && !records.isEmpty {
                                clearButton
                            }
                        }
                        .padding(.top, 4)
                    } else if !records.isEmpty {
                        HStack {
                            Text("共 \(records.count) 条记录")
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.45))
                            Spacer()
                            if !musicOnly { clearButton }
                        }
                    }

                    if records.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: musicOnly ? "music.note" : "clock.arrow.circlepath")
                                .font(AnimeFont.s(size: 36, weight: .light))
                                .foregroundStyle(Color.primary.opacity(0.25))
                            Text(L(musicOnly ? "还没有音乐播放记录" : "还没有播放记录"))
                                .font(AnimeFont.s(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.55))
                            Text(L(musicOnly ? "播放过的歌曲会记录在这里" : "随便点开一集动画，这里就会记住进度"))
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.38))
                        }
                        .padding(.top, 90)
                    } else {
                        ForEach(recordGroups, id: \.key) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(group.title)
                                        .font(AnimeFont.s(size: 14, weight: .bold))
                                        .foregroundStyle(Color.primary.opacity(0.85))
                                    Spacer()
                                    Text("\(group.records.count) 条")
                                        .font(AnimeFont.s(size: 11))
                                        .foregroundStyle(Color.primary.opacity(0.4))
                                }
                                .padding(.top, 4)
                                ForEach(group.records) { rec in
                                    historyRow(rec)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, showsHeader ? 120 : 40)
            }
        }
        .alert(L("清空播放历史？"), isPresented: $confirmClear) {
            Button(L("取消"), role: .cancel) {}
            Button(L("清空"), role: .destructive) {
                library.clearHistory()
                toast.show("播放历史已清空")
            }
        } message: {
            Text(L("清空后无法恢复，收藏不受影响。"))
        }
        .toolbar(.hidden, for: .tabBar)
        .onAppear { AppChromeState.shared.hideDock(chromeToken) }
        .onDisappear { AppChromeState.shared.showDock(chromeToken) }
        .fullScreenCover(item: $musicRequest) { req in
            MusicPlayerView(request: req, onClose: { musicRequest = nil })
                .environmentObject(library)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private var clearButton: some View {
        Button {
            confirmClear = true
        } label: {
            Text(L("清空"))
                .font(AnimeFont.s(size: 13, weight: .semibold))
                .foregroundStyle(AnimeColor.pink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AnimeColor.pink.opacity(0.10), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func itemFor(_ rec: WatchRecord) -> AnimeItem {
        AnimeItem(id: rec.animeId, name: rec.name, pic: rec.pic, remark: "", year: "", area: "",
                  siteSubID: rec.siteSubID ?? "", siteKey: rec.siteKey ?? "", siteName: rec.siteName ?? "")
    }

    private func historyRow(_ rec: WatchRecord) -> some View {
        HStack(spacing: 10) {
            if isMusicRecord(rec) {
                Button {
                    Task { await openMusicRecord(rec) }
                } label: {
                    historyRowContent(rec)
                }
                .buttonStyle(.plain)
                .disabled(openingMusicId != nil)
            } else {
                NavigationLink {
                    AnimeDetailView(item: itemFor(rec), autoResume: true)
                } label: {
                    historyRowContent(rec)
                }
                .buttonStyle(.plain)
            }

            Button {
                library.removeHistory(rec.animeId)
                toast.show("已删除这条记录")
            } label: {
                Image(systemName: "xmark")
                    .font(AnimeFont.s(size: 10, weight: .bold))
                    .foregroundStyle(Color.primary.opacity(0.45))
                    .frame(width: 28, height: 28)
                    .background(Color.primary.opacity(0.07), in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private func historyRowContent(_ rec: WatchRecord) -> some View {
        let music = isMusicRecord(rec)
        return HStack(spacing: 12) {
            AnimeImage(urlString: rec.pic, corner: 10)
                .frame(width: 60, height: 80)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(rec.name)
                        .font(AnimeFont.s(size: 14, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.92))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(AnimeDateSection.time(for: rec.updatedAt))
                        .font(AnimeFont.s(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.42))
                }
                Text(music
                     ? "听到 第 \(rec.episode + 1) 首 · \(rec.residualText)"
                     : "看到 第 \(rec.episode + 1) 集 · \(rec.residualText)")
                    .font(AnimeFont.s(size: 11.5))
                    .foregroundStyle(Color.primary.opacity(0.5))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    AnimeTag(text: rec.sourceName, color: AnimeColor.blue)
                    if openingMusicId == rec.id {
                        ProgressView()
                            .scaleEffect(0.7)
                    } else {
                        Text(L(music ? "继续播放" : "继续观看"))
                            .font(AnimeFont.s(size: 11.5, weight: .semibold))
                            .foregroundStyle(AnimeColor.blue)
                    }
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill(AnimeColor.blue)
                            .frame(width: max(4, geo.size.width * rec.progress))
                    }
                }
                .frame(height: 3.5)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(AnimeFont.s(size: 12, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.3))
        }
        .padding(10)
        .background(Color(uiColor: .secondarySystemGroupedBackground).opacity(0.86),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
        .contentShape(Rectangle())
    }

    private func openMusicRecord(_ rec: WatchRecord) async {
        guard openingMusicId == nil else { return }
        await MainActor.run { openingMusicId = rec.id }
        do {
            let request: MusicPlayRequest
            if rec.play == "netease" || rec.sourceName.contains("网易云") {
                var songId = rec.animeId
                if songId.hasPrefix("netease-") { songId = String(songId.dropFirst(8)) }
                else if songId.hasPrefix("netease:") { songId = String(songId.dropFirst(8)) }
                guard !songId.isEmpty else { throw AnimeError.message("无效的网易云歌曲记录") }
                let source = AnimeSource(id: "netease",
                                         name: L("网易云音乐"),
                                         play: "netease",
                                         quality: "",
                                         episodes: [rec.name],
                                         directURLs: ["netease:\(songId)"])
                request = MusicPlayRequest(animeId: rec.animeId,
                                           name: rec.name,
                                           pic: rec.pic,
                                           source: source,
                                           startIndex: 0,
                                           resumePosition: rec.position,
                                           siteSubID: rec.siteSubID ?? "",
                                           siteKey: "netease",
                                           siteName: L("网易云音乐"))
            } else {
                var site: TVBoxSite?
                if let subID = rec.siteSubID, let key = rec.siteKey {
                    site = SubscriptionStore.shared.site(subID: subID, key: key)
                }
                if site == nil {
                    site = SubscriptionStore.shared.subscriptions.flatMap { $0.sites }.first { $0.key == "hanxiaoquan" }
                }
                let detail = try await ContentService.detail(id: rec.animeId, site: site)
                let sources = await ContentService.buildSources(detail: detail, site: site)
                guard let matched = sources.first(where: { $0.play == rec.play && (rec.quality.isEmpty || $0.quality.isEmpty || $0.quality == rec.quality) }) ?? sources.first else {
                    throw AnimeError.message("无法获取音乐播放线路")
                }
                let index = min(max(rec.episode, 0), max(matched.episodes.count - 1, 0))
                request = MusicPlayRequest(animeId: rec.animeId,
                                           name: rec.name,
                                           pic: rec.pic,
                                           source: matched,
                                           startIndex: index,
                                           resumePosition: rec.position,
                                           siteSubID: rec.siteSubID ?? "",
                                           siteKey: rec.siteKey ?? "",
                                           siteName: rec.siteName ?? "")
            }
            await MainActor.run {
                openingMusicId = nil
                musicRequest = request
            }
        } catch {
            await MainActor.run {
                openingMusicId = nil
                toast.show(error.localizedDescription)
            }
        }
    }
}

// MARK: - 设置

struct AnimeSettingsView: View {
    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @EnvironmentObject private var store: SubscriptionStore
    @ObservedObject private var profile = UserProfileStore.shared
    @AppStorage("anime.lang") private var langRaw = "zh"

    @State private var confirmClear = false
    @State private var showTip = false
    @State private var showSubscriptions = false
    @State private var showLiveSubscriptions = false
    @State private var pendingLang: AppLanguage?
    @State private var showLangConfirm = false
    @State private var showEditProfile = false
    @State private var showGiftCard = false
    @State private var showPlayerSettings = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private var userID: String {
        if let saved = UserDefaults.standard.string(forKey: "anime.userId"), !saved.isEmpty { return saved }
        let newID = "GT" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10))
        UserDefaults.standard.set(newID, forKey: "anime.userId")
        return newID
    }

    private var musicHistoryCount: Int {
        library.history.filter {
            $0.play == "kuwo" || $0.play == "netease" || $0.sourceName.contains("酷我") || $0.sourceName.contains("网易云")
        }.count
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                LinearGradient(colors: [Color(uiColor: .secondarySystemGroupedBackground).opacity(0.75), Color(uiColor: .systemGroupedBackground)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        settingsTopBar
                        profileHeader
                        quickLinks

                        // 内容与订阅（礼品卡入口在订阅管理上方）
                        settingsCard {
                            Button {
                                showGiftCard = true
                            } label: {
                                settingsRow(icon: "gift.fill", color: Color(red: 1.0, green: 0.78, blue: 0.22),
                                            title: L("礼品卡兑换"),
                                            detail: L("兑换 VIP 会员"))
                            }
                            .buttonStyle(.plain)

                            settingsDivider

                            Button {
                                showSubscriptions = true
                            } label: {
                                settingsRow(icon: "square.stack.3d.up", color: .white,
                                            title: L("订阅管理"),
                                            detail: "\(store.allSites().count) \(L("源"))")
                            }
                            .buttonStyle(.plain)

                            settingsDivider

                            Button {
                                showLiveSubscriptions = true
                            } label: {
                                settingsRow(icon: "tv", color: .white,
                                            title: L("直播订阅"),
                                            detail: "\(store.liveSubscriptions.count) \(L("个"))")
                            }
                            .buttonStyle(.plain)
                        }

                        // 语言
                        settingsCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Label(L("语言"), systemImage: "globe")
                                    .font(AnimeFont.s(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.primary.opacity(0.78))
                                HStack(spacing: 8) {
                                    ForEach(AppLanguage.allCases) { lang in
                                        languageChip(lang)
                                    }
                                }
                            }
                            .padding(14)
                        }

                        // 播放器设置
                        settingsCard {
                            Button {
                                showPlayerSettings = true
                            } label: {
                                settingsRow(icon: "play.rectangle.fill", color: .white,
                                            title: L("播放器设置"),
                                            detail: L("分辨率 / 连播 / 进度"))
                            }
                            .buttonStyle(.plain)
                        }

                        // 数据与清理
                        settingsCard {
                            Button {
                                confirmClear = true
                            } label: {
                                settingsRow(icon: "trash", color: .white,
                                            title: L("清空播放历史"),
                                            detail: library.history.isEmpty ? L("暂无记录") : "\(library.history.count) " + L("条"))
                            }
                            .buttonStyle(.plain)

                            settingsDivider

                            Button {
                                AnimeImageLoader.shared.clear()
                                AnimeQRLoader.cache.removeAllObjects()
                                URLCache.shared.removeAllCachedResponses()
                                toast.show(L("封面缓存已清除"))
                            } label: {
                                settingsRow(icon: "photo.on.rectangle", color: .white,
                                            title: L("清除封面缓存"), detail: "")
                            }
                            .buttonStyle(.plain)
                        }

                        // 其他
                        settingsCard {
                            Button {
                                openDeveloper()
                            } label: {
                                settingsRow(icon: "person", color: .white,
                                            title: L("开发者"), detail: "Greasy")
                            }
                            .buttonStyle(.plain)

                            settingsDivider

                            Button {
                                showTip = true
                            } label: {
                                settingsRow(icon: "heart", color: .white,
                                            title: L("赞赏开发者"), detail: L("为爱发电"))
                            }
                            .buttonStyle(.plain)
                        }

                        Text("Greasy TV \(version)")
                            .font(AnimeFont.s(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.35))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AnimeItem.self) { item in
                AnimeDetailView(item: item)
            }
        }
        .fullScreenCover(isPresented: $showTip) {
            AnimeTipSheet()
                .environmentObject(toast)
        }
        .sheet(isPresented: $showEditProfile) {
            UserProfileEditSheet()
                .environmentObject(toast)
        }
        .sheet(isPresented: $showGiftCard) {
            GiftCardRedeemSheet()
                .environmentObject(store)
                .environmentObject(toast)
        }
        .sheet(isPresented: $showPlayerSettings) {
            AnimePlayerSettingsView()
        }
        .onAppear {
            SubscriptionStore.shared.refreshRemoteConfig(force: true)
            Task { await profile.refresh() }
        }
        .fullScreenCover(isPresented: $showSubscriptions) {
            NavigationStack {
                SubscriptionManagementView()
            }
            .environmentObject(store)
            .environmentObject(toast)
        }
        .fullScreenCover(isPresented: $showLiveSubscriptions) {
            NavigationStack {
                LiveSubscriptionView()
            }
            .environmentObject(store)
            .environmentObject(toast)
        }
        .alert(L("切换语言"), isPresented: $showLangConfirm) {
            Button(L("取消"), role: .cancel) { pendingLang = nil }
            Button(L("切换")) {
                if let target = pendingLang {
                    pendingLang = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                        LangStore.set(target)
                    }
                }
            }
        } message: {
            if let target = pendingLang {
                Text(switchMessage(target))
            }
        }
        .alert(L("清空播放历史？"), isPresented: $confirmClear) {
            Button(L("取消"), role: .cancel) {}
            Button(L("清空"), role: .destructive) {
                library.clearHistory()
                toast.show("播放历史已清空")
            }
        } message: {
            Text(L("清空后无法恢复，收藏不受影响。"))
        }
    }

    private var settingsTopBar: some View {
        HStack {
            NavigationLink {
                AnimeNoticesPageView()
            } label: {
                Image(systemName: "bell")
                    .font(AnimeFont.s(size: 17, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.85))
                    .frame(width: 38, height: 38)
                    .background(Color.primary.opacity(0.06), in: Circle())
                    .overlay(alignment: .topTrailing) {
                        if store.hasUnreadNotice {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 9, height: 9)
                                .overlay(Circle().strokeBorder(Color(uiColor: .systemGroupedBackground), lineWidth: 1.2))
                                .offset(x: -2, y: 2)
                        }
                    }
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { store.markNoticesRead() })

            Spacer()

            VStack(spacing: 2) {
                Text(L("我的"))
                    .font(AnimeFont.s(size: 19, weight: .bold))
                    .foregroundStyle(Color.primary)
                Text("ID: \(userID)")
                    .font(AnimeFont.s(size: 10.5))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }

            Spacer()

            NavigationLink {
                SupportChatView()
                    .environmentObject(store)
            } label: {
                Image(systemName: "message.fill")
                    .font(AnimeFont.s(size: 16, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.85))
                    .frame(width: 38, height: 38)
                    .background(Color.primary.opacity(0.06), in: Circle())
                    .overlay(alignment: .topTrailing) {
                        if store.remoteSupportUnread > 0 {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 9, height: 9)
                                .overlay(Circle().strokeBorder(Color(uiColor: .systemGroupedBackground), lineWidth: 1.2))
                                .offset(x: -2, y: 2)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("联系客服"))
        }
        .padding(.top, 4)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var quickLinks: some View {
        HStack(spacing: 10) {
            quickLink(title: L("记录"), icon: "clock", count: "\(library.history.count)") {
                AnimeHistoryList(showsHeader: false)
                    .navigationTitle(L("播放历史"))
                    .navigationBarTitleDisplayMode(.inline)
            }
            quickLink(title: L("收藏"), icon: "heart", count: "\(library.favorites.count)") {
                AnimeFavoritesList(showsHeader: false)
                    .navigationTitle(L("收藏记录"))
                    .navigationBarTitleDisplayMode(.inline)
            }
            quickLink(title: L("音乐播放记录"), icon: "music.note", count: "\(musicHistoryCount)") {
                AnimeHistoryList(showsHeader: false, musicOnly: true)
                    .navigationTitle("音乐播放记录")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func quickLink<Destination: View>(title: String, icon: String, count: String,
                                             @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(AnimeFont.s(size: 18, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.8))
                Text(title)
                    .font(AnimeFont.s(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(count)
                    .font(AnimeFont.s(size: 11))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    private var settingsDivider: some View {
        Divider()
            .overlay(Color.primary.opacity(0.08))
            .padding(.leading, 48)
    }

    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }

    // 顶部：Ins 光圈头像 + VIP 皇冠 / 昵称 / 简介
    private var profileHeader: some View {
        let vipActive = store.isEffectiveVIPActive
        let gold = Color(red: 1.0, green: 0.78, blue: 0.22)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 13) {
                Button {
                    showEditProfile = true
                } label: {
                    ZStack {
                        Circle()
                            .stroke(
                                AngularGradient(
                                    gradient: Gradient(colors: [
                                        Color(red: 0.99, green: 0.80, blue: 0.18),
                                        Color(red: 0.99, green: 0.45, blue: 0.12),
                                        Color(red: 0.94, green: 0.22, blue: 0.48),
                                        Color(red: 0.61, green: 0.24, blue: 0.91),
                                        Color(red: 0.99, green: 0.80, blue: 0.18)
                                    ]),
                                    center: .center
                                ),
                                lineWidth: 2.2
                            )
                            .frame(width: 64, height: 64)
                        userAvatarImage
                            .frame(width: 56, height: 56)
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(Color(uiColor: .systemGroupedBackground), lineWidth: 1.5))
                    }
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text(profile.displayNickname)
                            .font(AnimeFont.s(size: 18, weight: .bold))
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                        Image(systemName: "crown.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(vipActive ? gold : Color.gray.opacity(0.65))
                    }
                    Text(vipActive ? "VIP 会员 · 到期 \(store.effectiveVIPExpireDisplay ?? "")" : "普通用户")
                        .font(AnimeFont.s(size: 11.5, weight: .semibold))
                        .foregroundStyle(vipActive ? gold : Color.primary.opacity(0.45))
                    Text(profile.displayBio)
                        .font(AnimeFont.s(size: 12))
                        .foregroundStyle(Color.primary.opacity(0.55))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Button {
                    showEditProfile = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "pencil")
                            .font(.system(size: 11, weight: .semibold))
                        Text(L("编辑"))
                            .font(AnimeFont.s(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(AnimeColor.blue)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(AnimeColor.blue.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animeCard(padding: 14, corner: 20)
        .padding(.top, 4)
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private var userAvatarImage: some View {
        if let url = URL(string: profile.avatarUrl), !profile.avatarUrl.isEmpty {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    defaultAvatarPlaceholder
                }
            }
        } else {
            defaultAvatarPlaceholder
        }
    }

    private var defaultAvatarPlaceholder: some View {
        ZStack {
            LinearGradient(colors: [AnimeColor.purple, AnimeColor.blue], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "person.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
        }
    }

    private func languageChip(_ lang: AppLanguage) -> some View {
        let active = langRaw == lang.rawValue
        return Button {
            guard !active else { return }
            pendingLang = lang
            showLangConfirm = true
        } label: {
            Text(lang.title)
                .font(AnimeFont.text(lang.title, size: 12.5, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? .white : Color.primary.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(active ? Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0) : Color.primary.opacity(0.055),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(active ? Color.clear : Color.primary.opacity(0.07), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }

    private func switchMessage(_ target: AppLanguage) -> String {
        switch target {
        case .zh: return L("确定要把界面语言切换为简体中文吗？切换后界面会重新加载。")
        case .en: return L("确定要把界面语言切换为 English 吗？切换后界面会重新加载。")
        case .ug: return L("确定要把界面语言切换为 ئۇيغۇرچە 吗？切换后界面会重新加载。")
        }
    }

    private func settingsRow(icon: String, color: Color, title: String, detail: String) -> some View {
        let highlighted = icon == "gift.fill"
        return HStack(spacing: 12) {
            Image(systemName: icon)
                .font(AnimeFont.s(size: 15, weight: .medium))
                .foregroundStyle(highlighted ? color : Color.primary.opacity(0.72))
                .frame(width: 24, height: 24)
            Text(L(title))
                .font(AnimeFont.s(size: 14, weight: highlighted ? .bold : .medium))
                .foregroundStyle(highlighted ? color : Color.primary.opacity(0.92))
            Spacer()
            if !detail.isEmpty {
                Text(detail)
                    .font(AnimeFont.s(size: 12, weight: highlighted ? .semibold : .regular))
                    .foregroundStyle(highlighted ? color.opacity(0.85) : Color.primary.opacity(0.42))
                    .lineLimit(1)
            }
            Image(systemName: LangStore.isUg ? "chevron.left" : "chevron.right")
                .font(AnimeFont.s(size: 11, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.28))
                .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }

    private func openDeveloper() {
        // 优先唤起 QQ 名片页；没有 QQ 则回退网页版
        let card = "mqqapi://card/show_pslcard?src_type=internal&version=1&uin=1628818830&card_type=person&source=sharecard"
        let web = "https://ti.qq.com/open_qq/index2.html?url=mqqapi%3A%2F%2Fuserprofile%2Ffriend_profile_card%3Fsrc_type%3Dweb%26version%3D1.0%26source%3D2%26uin%3D1628818830"

        if let url = URL(string: card), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:]) { ok in
                if ok { return }
                if let fallback = URL(string: web) { UIApplication.shared.open(fallback) }
            }
            return
        }
        if let url = URL(string: web) {
            UIApplication.shared.open(url, options: [:]) { ok in
                if !ok {
                    UIPasteboard.general.string = "1628818830"
                    toast.show("没安装 QQ，QQ 号已复制：1628818830")
                }
            }
        }
    }
}


// MARK: - 通知列表（后台远程发送，独立页面 + 详情 + 右滑删除）

enum AnimeNoticeTime {
    static func format(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "" }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = iso.date(from: raw)
        if date == nil {
            iso.formatOptions = [.withInternetDateTime]
            date = iso.date(from: raw)
        }
        if let date {
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "yyyy-MM-dd HH:mm"
            return f.string(from: date)
        }
        var text = raw.replacingOccurrences(of: "T", with: " ").replacingOccurrences(of: "Z", with: "")
        if text.count >= 16 { text = String(text.prefix(16)) }
        return text
    }
}

struct OfficialNoticeBadge: View {
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 10, weight: .bold))
            Text("官方")
                .font(AnimeFont.s(size: 10, weight: .bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            LinearGradient(colors: [Color(red: 1.0, green: 0.48, blue: 0.22),
                                    Color(red: 1.0, green: 0.25, blue: 0.20)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: Capsule()
        )
    }
}

struct AnimeNoticesPageView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: SubscriptionStore
    @State private var selectedNotice: RemoteNotice?
    @State private var chromeToken = UUID().uuidString

    var body: some View {
        ZStack {
            AnimeBackground()
            let notices = store.visibleNotices
            if notices.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "bell.slash")
                        .font(.system(size: 34, weight: .light))
                        .foregroundStyle(Color.primary.opacity(0.3))
                    Text("暂无通知")
                        .font(AnimeFont.s(size: 15, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.6))
                    Text("右滑通知可删除")
                        .font(AnimeFont.s(size: 12))
                        .foregroundStyle(Color.primary.opacity(0.4))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(notices) { notice in
                        Button {
                            selectedNotice = notice
                        } label: {
                            AnimeNoticeRow(notice: notice)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    store.dismissNotice(notice)
                                }
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .padding(.top, 4)
            }
        }
        .background(
            NavigationLink(isActive: Binding(
                get: { selectedNotice != nil },
                set: { if !$0 { selectedNotice = nil } }
            )) {
                if let notice = selectedNotice {
                    AnimeNoticeDetailView(notice: notice)
                }
            } label: {
                EmptyView()
            }
            .hidden()
        )
.toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 10) {
                AnimeNavCircleButton(icon: "chevron.left") { dismiss() }
                Spacer()
                Text(L("通知消息"))
                    .font(AnimeFont.s(size: 17, weight: .semibold))
                    .foregroundStyle(Color.primary)
                Spacer()
                Color.clear.frame(width: 42, height: 42)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 8)
            .environment(\.layoutDirection, .leftToRight)
        }
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            store.markNoticesRead()
            AppChromeState.shared.hideDock(chromeToken)
        }
        .onDisappear {
            AppChromeState.shared.showDock(chromeToken)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct AnimeNoticeRow: View {
    let notice: RemoteNotice

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 7) {
                if notice.official {
                    OfficialNoticeBadge()
                }
                if !notice.version.isEmpty {
                    Text("新版本 v\(notice.version)")
                        .font(AnimeFont.s(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(AnimeColor.blue, in: Capsule())
                }
                if notice.force {
                    Text("强制更新")
                        .font(AnimeFont.s(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.red.opacity(0.85), in: Capsule())
                }
                Text(notice.title.isEmpty ? "通知" : notice.title)
                    .font(AnimeFont.s(size: 15, weight: .bold))
                    .foregroundStyle(Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.3))
                    .padding(.top, 3)
            }
            if !notice.content.isEmpty {
                Text(notice.content)
                    .font(AnimeFont.s(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.72))
                    .lineSpacing(3)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            let timeText = AnimeNoticeTime.format(notice.createdAt)
            if !timeText.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "clock")
                        .font(.system(size: 10.5, weight: .medium))
                    Text(timeText)
                        .font(AnimeFont.s(size: 11))
                }
                .foregroundStyle(Color.primary.opacity(0.42))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct AnimeNoticeDetailView: View {
    let notice: RemoteNotice
    @Environment(\.dismiss) private var dismiss
    @State private var chromeToken = UUID().uuidString

    var body: some View {
        ZStack {
            AnimeBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    if notice.official {
                        HStack(spacing: 7) {
                            OfficialNoticeBadge()
                            Text("来自官方通知")
                                .font(AnimeFont.s(size: 12, weight: .semibold))
                                .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.24))
                            Spacer(minLength: 0)
                        }
                    }
                    if !notice.version.isEmpty || notice.force {
                        HStack(spacing: 7) {
                            if !notice.version.isEmpty {
                                Text("新版本 v\(notice.version)")
                                    .font(AnimeFont.s(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(AnimeColor.blue, in: Capsule())
                            }
                            if notice.force {
                                Text("强制更新")
                                    .font(AnimeFont.s(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.red.opacity(0.85), in: Capsule())
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    Text(notice.title.isEmpty ? "通知" : notice.title)
                        .font(AnimeFont.s(size: 20, weight: .bold))
                        .foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !notice.content.isEmpty {
                        Text(notice.content)
                            .font(AnimeFont.s(size: 14))
                            .foregroundStyle(Color.primary.opacity(0.82))
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    let timeText = AnimeNoticeTime.format(notice.createdAt)
                    if !timeText.isEmpty {
                        HStack(spacing: 5) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                            Text(timeText)
                                .font(AnimeFont.s(size: 12))
                        }
                        .foregroundStyle(Color.primary.opacity(0.45))
                        .padding(.top, 4)
                    }
                    if !notice.url.isEmpty, let link = URL(string: notice.url) {
                        Button {
                            UIApplication.shared.open(link)
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "arrow.down.circle.fill")
                                Text(notice.version.isEmpty ? "立即更新 / 打开链接" : "立即更新 v\(notice.version)")
                                    .font(AnimeFont.s(size: 14, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(AnimeColor.blue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 8)
                    }
                }
                .padding(16)
                .animeCard(padding: 0, corner: 18)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 30)
            }
        }
.toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 10) {
                AnimeNavCircleButton(icon: "chevron.left", liquidGlass: true) { dismiss() }
                Spacer()
                Text(L("通知详情"))
                    .font(AnimeFont.s(size: 17, weight: .semibold))
                    .foregroundStyle(Color.primary)
                Spacer()
                Color.clear.frame(width: 42, height: 42)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 8)
            .environment(\.layoutDirection, .leftToRight)
        }
        .toolbar(.hidden, for: .tabBar)
        .onAppear { AppChromeState.shared.hideDock(chromeToken) }
        .onDisappear { AppChromeState.shared.showDock(chromeToken) }
        .environment(\.layoutDirection, .leftToRight)
    }
}


// MARK: - 用户资料编辑（昵称 / 简介）

struct UserProfileEditSheet: View {
    @EnvironmentObject private var toast: AnimeToastCenter
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var profile = UserProfileStore.shared
    @State private var nickname = ""
    @State private var bio = ""
    @State private var saving = false
    @State private var pickerItem: PhotosPickerItem?

    var body: some View {
        ZStack {
            AnimeBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("编辑个人资料"))
                                .font(AnimeFont.s(size: 18, weight: .bold))
                                .foregroundStyle(Color.primary)
                            Text(L("头像、昵称、简介会同步到管理端"))
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.5))
                        }
                        Spacer()
                        AnimeNavCircleButton(icon: "xmark") { dismiss() }
                    }

                    HStack(spacing: 14) {
                        PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                            ZStack(alignment: .bottomTrailing) {
                                editAvatarImage
                                    .frame(width: 68, height: 68)
                                    .clipShape(Circle())
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 1))
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(AnimeColor.blue, in: Circle())
                                    .overlay(Circle().strokeBorder(Color(uiColor: .systemGroupedBackground), lineWidth: 1.5))
                                    .offset(x: 1, y: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("更换头像"))
                                .font(AnimeFont.s(size: 14, weight: .semibold))
                                .foregroundStyle(Color.primary)
                            Text(profile.isUploading ? L("头像上传中…") : L("点击左侧头像选择图片"))
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.5))
                            if profile.isUploading { ProgressView().tint(AnimeColor.blue) }
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 5) {
                        Text(L("用户昵称"))
                            .font(AnimeFont.s(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.55))
                        TextField(L("请输入昵称（最多 30 字）"), text: $nickname)
                            .font(AnimeFont.s(size: 14))
                            .foregroundStyle(Color.primary)
                            .padding(12)
                            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(L("用户简介"))
                            .font(AnimeFont.s(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.55))
                        TextEditor(text: $bio)
                            .font(AnimeFont.s(size: 14))
                            .foregroundStyle(Color.primary)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .frame(height: 110)
                            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    Button {
                        save()
                    } label: {
                        HStack {
                            if saving { ProgressView().tint(.white) }
                            Text(L("保存资料"))
                                .font(AnimeFont.s(size: 15, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(AnimeColor.blue, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(saving)
                }
                .padding(18)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            nickname = profile.nickname
            bio = profile.bio
        }
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    let ok = await profile.uploadAvatar(data, mime: "image/jpeg")
                    await MainActor.run {
                        if ok { toast.show(L("头像已更新")) } else { toast.show(profile.errorText ?? L("头像上传失败")) }
                        pickerItem = nil
                    }
                } else {
                    await MainActor.run { pickerItem = nil }
                }
            }
        }
    }

    @ViewBuilder
    private var editAvatarImage: some View {
        if let url = URL(string: profile.avatarUrl), !profile.avatarUrl.isEmpty {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    editAvatarPlaceholder
                }
            }
        } else {
            editAvatarPlaceholder
        }
    }

    private var editAvatarPlaceholder: some View {
        ZStack {
            LinearGradient(colors: [AnimeColor.purple, AnimeColor.blue], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "person.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
        }
    }

    private func save() {
        saving = true
        Task {
            let ok = await profile.save(nickname: nickname, bio: bio)
            await MainActor.run {
                saving = false
                if ok {
                    toast.show(L("资料已保存"))
                    dismiss()
                } else {
                    toast.show(profile.errorText ?? L("保存失败"))
                }
            }
        }
    }
}

// MARK: - 礼品卡兑换会员

struct GiftCardRedeemSheet: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var toast: AnimeToastCenter
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var message = ""
    @State private var succeeded = false
    @State private var showSuccess = false
    @State private var successRecord: GiftCardRedemptionRecord?
    @State private var animateSuccess = false

    private var gold: Color { Color(red: 1.0, green: 0.78, blue: 0.22) }

    var body: some View {
        ZStack {
            AnimeBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("礼品卡兑换"))
                                .font(AnimeFont.s(size: 18, weight: .bold))
                                .foregroundStyle(Color.primary)
                            Text(L("输入卡密兑换 VIP 会员"))
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.5))
                        }
                        Spacer()
                        Button(L("关闭")) { dismiss() }
                            .font(AnimeFont.s(size: 14, weight: .semibold))
                            .foregroundStyle(AnimeColor.blue)
                            .buttonStyle(.plain)
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "gift.fill")
                            .foregroundStyle(AnimeColor.blue)
                        TextField(L("请输入礼品卡卡密"), text: $code)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(AnimeFont.s(size: 14, weight: .semibold))
                            .foregroundStyle(Color.primary)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Button {
                        redeem()
                    } label: {
                        Text(L("立即兑换"))
                            .font(AnimeFont.s(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(AnimeColor.blue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if !message.isEmpty {
                        Text(message)
                            .font(AnimeFont.s(size: 12.5, weight: .medium))
                            .foregroundStyle(succeeded ? AnimeColor.blue : AnimeColor.pink)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background((succeeded ? AnimeColor.blue : AnimeColor.pink).opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "crown.fill")
                                .foregroundStyle(store.isEffectiveVIPActive ? gold : Color.gray.opacity(0.65))
                            Text(store.isEffectiveVIPActive ? L("当前是 VIP 会员") : L("当前是普通用户"))
                                .font(AnimeFont.s(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.primary)
                        }
                        if let until = store.effectiveVIPExpireDisplay, store.isEffectiveVIPActive {
                            Text(L("会员到期时间：") + until)
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.55))
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(18)
            }

            if showSuccess, let rec = successRecord {
                successOverlay(rec)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: showSuccess)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func successOverlay(_ rec: GiftCardRedemptionRecord) -> some View {
        ZStack {
            Color.black.opacity(0.68).ignoresSafeArea()
                .onTapGesture { closeSuccess() }
            RadialGradient(colors: [gold.opacity(0.38), Color.clear], center: .center, startRadius: 10, endRadius: 240)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 14) {
                ZStack {
                    ForEach(0..<16, id: \.self) { i in
                        let angle = Double(i) / 16.0 * Double.pi * 2.0
                        Circle()
                            .fill(i % 2 == 0 ? gold : Color.white.opacity(0.85))
                            .frame(width: i % 3 == 0 ? 8 : 5, height: i % 3 == 0 ? 8 : 5)
                            .offset(x: animateSuccess ? CGFloat(cos(angle)) * 128 : 0,
                                    y: animateSuccess ? CGFloat(sin(angle)) * 128 : 0)
                            .opacity(animateSuccess ? 0.15 : 1)
                    }
                    Circle()
                        .fill(RadialGradient(colors: [gold.opacity(0.55), Color.clear], center: .center, startRadius: 4, endRadius: 62))
                        .frame(width: 124, height: 124)
                    Image(systemName: "crown.fill")
                        .font(.system(size: 56, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(colors: [Color(red: 1.0, green: 0.94, blue: 0.62), gold, Color(red: 0.95, green: 0.58, blue: 0.08)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .shadow(color: gold.opacity(0.85), radius: 22, y: 0)
                        .scaleEffect(animateSuccess ? 1.0 : 0.25)
                        .rotationEffect(.degrees(animateSuccess ? 0 : -25))
                }
                .frame(height: 170)

                Text(L("恭喜您成为尊贵的 VIP 会员"))
                    .font(AnimeFont.s(size: 21, weight: .heavy))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .shadow(color: gold.opacity(0.55), radius: 12)

                VStack(spacing: 7) {
                    successRow(L("本次会员时长"), "\(rec.days) \(L("天"))")
                    successRow(L("会员到期时间"), store.formatVIPDate(rec.afterExpiry))
                    successRow(L("当前会员状态"), L("VIP 会员"))
                }
                .padding(14)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(gold.opacity(0.28), lineWidth: 1))

                Button {
                    closeSuccess()
                } label: {
                    Text(L("确认"))
                        .font(AnimeFont.s(size: 15, weight: .bold))
                        .foregroundStyle(.black.opacity(0.86))
                        .frame(width: 170, height: 44)
                        .background(gold, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(22)
            .frame(maxWidth: 360)
        }
        .onAppear {
            animateSuccess = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation(.spring(response: 0.7, dampingFraction: 0.68)) {
                    animateSuccess = true
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.5) {
                if showSuccess { closeSuccess() }
            }
        }
    }

    private func successRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(AnimeFont.s(size: 12)).foregroundStyle(.white.opacity(0.65))
            Spacer(minLength: 10)
            Text(value).font(AnimeFont.s(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
        }
    }

    private func closeSuccess() {
        withAnimation(.easeInOut(duration: 0.22)) {
            showSuccess = false
            animateSuccess = false
        }
    }

    private func redeem() {
        let input = code
        Task {
            let result = await store.redeemGiftCard(input)
            await MainActor.run {
                message = result.message
                succeeded = result.ok
                if result.ok {
                    code = ""
                    toast.show(result.message)
                    successRecord = store.lastGiftCardRedeem
                    showSuccess = successRecord != nil
                }
            }
        }
    }
}
