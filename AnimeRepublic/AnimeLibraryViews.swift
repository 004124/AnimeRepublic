import SwiftUI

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
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(library.favorites) { fav in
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
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, showsHeader ? 120 : 40)
            }
        }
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

    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @State private var chromeToken = UUID().uuidString
    @State private var confirmClear = false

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
                                Text(library.history.isEmpty ? "看过的动漫会记录在这里" : "共 \(library.history.count) 条记录")
                                    .font(AnimeFont.s(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                            }
                            Spacer()
                            if !library.history.isEmpty {
                                clearButton
                            }
                        }
                        .padding(.top, 4)
                    } else if !library.history.isEmpty {
                        HStack {
                            Text("共 \(library.history.count) 条记录")
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.45))
                            Spacer()
                            clearButton
                        }
                    }

                    if library.history.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(AnimeFont.s(size: 36, weight: .light))
                                .foregroundStyle(Color.primary.opacity(0.25))
                            Text(L("还没有播放记录"))
                                .font(AnimeFont.s(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.55))
                            Text(L("随便点开一集动画，这里就会记住进度"))
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.38))
                        }
                        .padding(.top, 90)
                    } else {
                        ForEach(library.history) { rec in
                            historyRow(rec)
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
        .onAppear { AppChromeState.shared.hideDock(chromeToken) }
        .onDisappear { AppChromeState.shared.showDock(chromeToken) }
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
            NavigationLink {
                AnimeDetailView(item: itemFor(rec), autoResume: true)
            } label: {
                HStack(spacing: 12) {
                    AnimeImage(urlString: rec.pic, corner: 10)
                        .frame(width: 60, height: 80)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(rec.name)
                            .font(AnimeFont.s(size: 14, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.92))
                            .lineLimit(1)
                        Text(rec.play == "kuwo" || rec.sourceName.contains("酷我")
                             ? "听到 第 \(rec.episode + 1) 首 · \(rec.residualText)"
                             : "看到 第 \(rec.episode + 1) 集 · \(rec.residualText)")
                            .font(AnimeFont.s(size: 11.5))
                            .foregroundStyle(Color.primary.opacity(0.5))
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            AnimeTag(text: rec.sourceName, color: AnimeColor.blue)
                            Text(L("继续观看"))
                                .font(AnimeFont.s(size: 11.5, weight: .semibold))
                                .foregroundStyle(AnimeColor.blue)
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
            .buttonStyle(.plain)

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
}

// MARK: - 设置

struct AnimeSettingsView: View {
    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @EnvironmentObject private var store: SubscriptionStore
    @AppStorage("anime.appearance") private var appearance = "system"
    @AppStorage("anime.lang") private var langRaw = "zh"

    @State private var confirmClear = false
    @State private var showTip = false
    @State private var showSubscriptions = false
    @State private var showLiveSubscriptions = false
    @State private var pendingLang: AppLanguage?
    @State private var showLangConfirm = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        profileHeader

                        // 记录
                        VStack(spacing: 0) {
                            NavigationLink {
                                AnimeHistoryList(showsHeader: false)
                                    .navigationTitle(L("播放历史"))
                                    .navigationBarTitleDisplayMode(.inline)
                            } label: {
                                settingsRow(icon: "clock.arrow.circlepath", color: AnimeColor.blue,
                                            title: "播放历史",
                                            detail: library.history.isEmpty ? "暂无记录" : "\(library.history.count) 条")
                            }
                            .buttonStyle(.plain)

                            Divider().overlay(Color.primary.opacity(0.08)).padding(.leading, 50)

                            NavigationLink {
                                AnimeFavoritesList(showsHeader: false)
                                    .navigationTitle(L("收藏记录"))
                                    .navigationBarTitleDisplayMode(.inline)
                            } label: {
                                settingsRow(icon: "heart.fill", color: AnimeColor.pink,
                                            title: "收藏记录",
                                            detail: library.favorites.isEmpty ? "暂无收藏" : "\(library.favorites.count) 部")
                            }
                            .buttonStyle(.plain)
                        }
                        .animeCard(padding: 4, corner: 18)

                        // 订阅管理（独立弹窗页面，不走二级导航）
                        Button {
                            showSubscriptions = true
                        } label: {
                            settingsRow(icon: "square.stack.3d.up.fill", color: AnimeColor.purple,
                                        title: L("订阅管理"),
                                        detail: "\(store.allSites().count) 源")
                        }
                        .buttonStyle(.plain)
                        .animeCard(padding: 4, corner: 18)

                        // 直播订阅（独立弹窗页面）
                        Button {
                            showLiveSubscriptions = true
                        } label: {
                            settingsRow(icon: "tv.fill", color: AnimeColor.green,
                                        title: L("直播订阅"),
                                        detail: "\(store.liveSubscriptions.count) 个")
                        }
                        .buttonStyle(.plain)
                        .animeCard(padding: 4, corner: 18)

                        // 外观
                        VStack(alignment: .leading, spacing: 10) {
                            Label(L("外观"), systemImage: "circle.lefthalf.filled")
                                .font(AnimeFont.s(size: 13, weight: .semibold))
                                .foregroundStyle(AnimeColor.blue)
                            HStack(spacing: 8) {
                                appearanceChip(id: "light", title: "浅色", icon: "sun.max.fill", color: AnimeColor.orange)
                                appearanceChip(id: "dark", title: "深色", icon: "moon.fill", color: Color(red: 0.36, green: 0.40, blue: 0.90))
                                appearanceChip(id: "system", title: "跟随系统", icon: "gearshape.fill", color: AnimeColor.blue)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .animeCard(padding: 14, corner: 18)

                        // 语言
                        VStack(alignment: .leading, spacing: 10) {
                            Label(L("语言"), systemImage: "globe")
                                .font(AnimeFont.s(size: 13, weight: .semibold))
                                .foregroundStyle(AnimeColor.blue)
                            HStack(spacing: 8) {
                                ForEach(AppLanguage.allCases) { lang in
                                    languageChip(lang)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .animeCard(padding: 14, corner: 18)

                        // 数据
                        VStack(spacing: 0) {
                            Button {
                                confirmClear = true
                            } label: {
                                settingsRow(icon: "trash.fill", color: AnimeColor.pink,
                                            title: "清空播放历史",
                                            detail: library.history.isEmpty ? "暂无记录" : "\(library.history.count) 条")
                            }
                            .buttonStyle(.plain)

                            Divider().overlay(Color.primary.opacity(0.08)).padding(.leading, 50)

                            Button {
                                AnimeImageLoader.shared.clear()
                                AnimeQRLoader.cache.removeAllObjects()
                                URLCache.shared.removeAllCachedResponses()
                                toast.show("封面缓存已清除")
                            } label: {
                                settingsRow(icon: "photo.stack.fill", color: AnimeColor.orange,
                                            title: "清除封面缓存", detail: "")
                            }
                            .buttonStyle(.plain)
                        }
                        .animeCard(padding: 4, corner: 18)

                        // 开发者
                        VStack(spacing: 0) {
                            Button {
                                openDeveloper()
                            } label: {
                                settingsRow(icon: "person.2.fill", color: AnimeColor.blue,
                                            title: "开发者", detail: "Greasy")
                            }
                            .buttonStyle(.plain)

                            Divider().overlay(Color.primary.opacity(0.08)).padding(.leading, 50)

                            Button {
                                showTip = true
                            } label: {
                                settingsRow(icon: "heart.fill", color: AnimeColor.pink,
                                            title: "赞赏开发者", detail: "为爱发电")
                            }
                            .buttonStyle(.plain)
                        }
                        .animeCard(padding: 4, corner: 18)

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
                    // 等系统弹窗完全收起后再切换语言并重建界面，避免 SwiftUI 在弹窗 dismiss 过程中重载整棵树导致闪退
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

    // 顶部：App 图标（同桌面图标）+ 名称版本 + 软件功能介绍
    private var profileHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image("AppLogo")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 62, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    }
                    .shadow(color: AnimeColor.blue.opacity(0.28), radius: 10, x: 0, y: 5)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Greasy TV")
                        .font(AnimeFont.s(size: 18, weight: .bold))
                        .foregroundStyle(Color.primary)
                    Text("版本 \(version)")
                        .font(AnimeFont.s(size: 12))
                        .foregroundStyle(Color.primary.opacity(0.5))
                }
                Spacer()
            }

        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animeCard(padding: 14, corner: 20)
        .padding(.top, 4)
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
                .background(active ? AnimeColor.blue : Color.primary.opacity(0.055),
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

    private func appearanceChip(id: String, title: String, icon: String, color: Color) -> some View {
        let active = appearance == id
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { appearance = id }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(AnimeFont.s(size: 11, weight: .semibold))
                    .foregroundStyle(active ? .white : color)
                Text(L(title))
                    .font(AnimeFont.s(size: 12.5, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? .white : Color.primary.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(active ? AnimeColor.blue : Color.primary.opacity(0.055),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(active ? Color.clear : Color.primary.opacity(0.07), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func settingsRow(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(AnimeFont.s(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(L(title))
                .font(AnimeFont.s(size: 14, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.88))
            Spacer()
            if !detail.isEmpty {
                Text(detail)
                    .font(AnimeFont.s(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.4))
                    .lineLimit(1)
            }
            Image(systemName: "chevron.right")
                .font(AnimeFont.s(size: 11, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.25))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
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
