import SwiftUI
import UIKit

/// 二级页面显示时隐藏底部 Dock（详情 / 搜索 / 历史 / 收藏）
final class AppChromeState: ObservableObject {
    static let shared = AppChromeState()
    @Published private(set) var dockHidden = false
    private var tokens = Set<String>()

    func hideDock(_ token: String) {
        tokens.insert(token)
        sync()
    }

    func showDock(_ token: String) {
        tokens.remove(token)
        sync()
    }

    /// 是否仍有二级页面在隐藏 Dock / TabBar（如搜索页、历史页）
    var hasHiddenPages: Bool { !tokens.isEmpty }

    private func sync() {
        let hidden = !tokens.isEmpty
        let apply: () -> Void = {
            if self.dockHidden != hidden { self.dockHidden = hidden }
            // 二级页面全部退出后，恢复系统 TabBar 的交互能力。
            // 详情页的 AnimeTabBarFix.forceHidden 会把 isUserInteractionEnabled 置为 false，
            // 若历史记录等中间页退出时不恢复，TabBar 虽然可见但点击会穿透到后方内容。
            if !hidden {
                AnimeTabBarFix.forceVisible()
            }
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }
}

/// 从详情页返回首页时立即恢复底部系统 TabBar，消除系统自带的延迟淡入动画
enum AnimeTabBarFix {
    static func forceVisible() { setTabBar(visible: true) }
    static func forceHidden() { setTabBar(visible: false) }

    private static func setTabBar(visible: Bool) {
        let apply: () -> Void = {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            for scene in scenes {
                for window in scene.windows {
                    var queue: [UIViewController] = []
                    if let root = window.rootViewController { queue.append(root) }
                    var visited = Set<ObjectIdentifier>()
                    while let vc = queue.popLast() {
                        let id = ObjectIdentifier(vc)
                        if visited.contains(id) { continue }
                        visited.insert(id)
                        if let tab = vc as? UITabBarController {
                            let bar = tab.tabBar
                            UIView.performWithoutAnimation {
                                bar.isHidden = !visible
                                bar.alpha = visible ? 1 : 0
                                bar.layer.removeAllAnimations()
                                bar.isUserInteractionEnabled = visible
                                tab.view.setNeedsLayout()
                                tab.view.layoutIfNeeded()
                            }
                        }
                        queue.append(contentsOf: vc.children)
                        if let presented = vc.presentedViewController { queue.append(presented) }
                    }
                }
            }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }
}

/// 复制影片链接使用的 App 内深链（greasy://detail?...）
final class AnimeDeepLinkCenter {
    static let shared = AnimeDeepLinkCenter()
    static let openDetailNotification = Notification.Name("anime.deepLink.openDetail")
    private var pendingItem: AnimeItem?
    private init() {}

    func handle(_ url: URL) {
        guard url.scheme?.lowercased() == "greasy", (url.host ?? "").lowercased() == "detail",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        var map: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            if let value = item.value { map[item.name] = value }
        }
        let id = map["id"] ?? ""
        guard !id.isEmpty else { return }
        let item = AnimeItem(id: id,
                             name: map["name"] ?? "",
                             pic: map["pic"] ?? "",
                             remark: "",
                             year: "",
                             area: "",
                             siteSubID: map["siteSubID"] ?? "",
                             siteKey: map["siteKey"] ?? "",
                             siteName: map["siteName"] ?? "")
        pendingItem = item
        NotificationCenter.default.post(name: Self.openDetailNotification, object: nil)
    }

    func consumePending() -> AnimeItem? {
        defer { pendingItem = nil }
        return pendingItem
    }
}

enum AnimeTab: String, CaseIterable, Identifiable {
    case home
    case more
    case live
    case music
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return L("首页")
        case .more: return L("发现")
        case .live: return L("直播")
        case .music: return L("音乐")
        case .settings: return L("我的")
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .live: return "tv.fill"
        case .more: return "square.grid.2x2.fill"
        case .music: return "music.note"
        case .settings: return "person.crop.circle.fill"
        }
    }
}

struct AnimeRootView: View {
    @State private var tab: AnimeTab = .home
    @State private var keyboardShown = false
    @State private var showMusicPlayer = false
    @State private var showNoticesFromPopup = false
    @State private var remoteSplashNotice: RemoteNotice?
    @State private var remoteSplashHandled = false
    @ObservedObject private var music = MusicPlayerViewModel.shared
    @ObservedObject private var dockState = MusicDockState.shared
    @ObservedObject private var chrome = AppChromeState.shared
    @ObservedObject private var remoteStore = SubscriptionStore.shared
    @ObservedObject private var launchState = AppLaunchState.shared
    @AppStorage("anime.lang") private var langRaw = "zh"

    private var language: AppLanguage { AppLanguage(rawValue: langRaw) ?? .zh }
    @StateObject private var library = AnimeLibrary()
    @StateObject private var toast = AnimeToastCenter()

    var body: some View {
        ZStack(alignment: .bottom) {
            AnimeBackground()

            TabView(selection: $tab) {
                tabPage(.home) { AnimeHomeView() }
                tabPage(.more) { AnimeMoreView() }
                tabPage(.live) { AnimeLiveView() }
                tabPage(.music) { AnimeMusicView() }
                tabPage(.settings) { AnimeSettingsView() }
            }
            .tint(AnimeColor.blue)
            .background(TabBarFontBridge())
        }
        .overlay {
            if remoteStore.isDeviceBlocked {
                blockedDeviceView
            }
        }
        .overlay {
            if launchState.splashFinished, let notice = remoteStore.activePopupNotice {
                RemoteNoticePopupView(notice: notice,
                                      onClose: { remoteStore.dismissPopupNotice(notice) },
                                      onOpenSupport: { showNoticesFromPopup = true })
                .transition(.opacity)
                .zIndex(100)
            }
        }
        .overlay {
            if let notice = remoteSplashNotice {
                RemoteSplashView(notice: notice) {
                    withAnimation(.easeOut(duration: 0.25)) {
                        remoteSplashNotice = nil
                    }
                }
                .transition(.opacity)
                .zIndex(300)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: remoteStore.isDeviceBlocked)
        .animation(.easeInOut(duration: 0.25), value: remoteStore.activePopupNotice?.id)
        .animation(.easeInOut(duration: 0.25), value: remoteSplashNotice?.id)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onChange(of: tab) { _ in
            if dockState.compact { dockState.compact = false }
        }
        .onChange(of: showMusicPlayer) { newValue in
            if !newValue && dockState.compact { dockState.compact = false }
        }
        .fullScreenCover(isPresented: $showMusicPlayer) {
            Group {
                if music.hasSession {
                    MusicPlayerView(request: music.request, onClose: { showMusicPlayer = false })
                        .environment(\.layoutDirection, .leftToRight)
                        .environmentObject(library)
                }
            }
        }
        .fullScreenCover(isPresented: $showNoticesFromPopup) {
            NavigationStack {
                AnimeNoticesPageView()
                    .environmentObject(SubscriptionStore.shared)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.18)) { keyboardShown = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.18)) { keyboardShown = false }
        }
        .preferredColorScheme(.dark)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                SubscriptionStore.shared.tickVIPClock()
                SubscriptionStore.shared.refreshRemoteConfig()
            }
        }
        .onAppear {
            if launchState.splashFinished {
                SubscriptionStore.shared.beginPopupSession()
            }
            SubscriptionStore.shared.refreshRemoteConfig()
            Task { await UserProfileStore.shared.refresh() }
            presentRemoteSplashIfNeeded()
        }
        .onChange(of: launchState.splashFinished) { finished in
            if finished {
                SubscriptionStore.shared.beginPopupSession()
            }
            presentRemoteSplashIfNeeded()
        }
        .onChange(of: remoteStore.activeSplashNotice?.id) { _ in
            presentRemoteSplashIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            if launchState.splashFinished {
                SubscriptionStore.shared.beginPopupSession()
            }
            SubscriptionStore.shared.refreshRemoteConfig(force: true)
            Task { await UserProfileStore.shared.refresh() }
        }
        .onOpenURL { url in
            tab = .home
            AnimeDeepLinkCenter.shared.handle(url)
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .environment(\.font, AnimeFont.s(size: 15))
        .id(langRaw)
        .animeToast()
        .environmentObject(library)
        .environmentObject(toast)
        .environmentObject(SubscriptionStore.shared)
    }

    /// 本地开屏动画结束后，如果后台配置了远程开屏页（图片 / HTML），每次冷启动展示一次
    private func presentRemoteSplashIfNeeded() {
        guard launchState.splashFinished, !remoteSplashHandled, remoteSplashNotice == nil else { return }
        guard let notice = remoteStore.activeSplashNotice else { return }
        remoteSplashHandled = true
        remoteSplashNotice = notice
    }

    @ViewBuilder
    private func tabPage<Content: View>(_ item: AnimeTab, @ViewBuilder content: () -> Content) -> some View {
        content()
            .tabItem {
                Label {
                    Text(item.title)
                        .font(AnimeFont.s(size: 10.5))
                } icon: {
                    Image(systemName: item.icon)
                }
            }
            .tag(item)
            .badge(item == .settings && (remoteStore.hasUnreadNotice || remoteStore.remoteSupportUnread > 0) ? 1 : 0)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                musicDockInset
            }
    }

    @ViewBuilder
    private var musicDockInset: some View {
        if !chrome.dockHidden && !keyboardShown && music.hasSession {
            Group {
                if dockState.compact {
                    HStack {
                        Spacer(minLength: 0)
                        MusicMiniPlayerCircle(vm: music) {
                            showMusicPlayer = true
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
                    .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
                } else {
                    MusicMiniPlayerView(vm: music) {
                        showMusicPlayer = true
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .animation(.spring(response: 0.32, dampingFraction: 0.86), value: music.hasSession)
            .animation(.spring(response: 0.30, dampingFraction: 0.86), value: dockState.compact)
        }
    }
}

extension AnimeRootView {
    private var blockedDeviceView: some View {
        ZStack {
            Color(red: 0.03, green: 0.04, blue: 0.04).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(Color(red: 239.0 / 255.0, green: 83.0 / 255.0, blue: 80.0 / 255.0))
                Text("设备已被限制使用")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                Text("当前设备已被管理员拉黑，暂时无法使用本应用。\n请联系管理员解除限制。")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                Text("设备 ID：\(SubscriptionStore.deviceId)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.38))
                    .padding(.top, 4)
            }
            .padding(.horizontal, 28)
        }
        .transition(.opacity)
        .zIndex(999)
    }
}

/// 将全局自定义字体应用到系统 TabView / UITabBarController 的标题项（不改动液态玻璃背景）。
private struct TabBarFontBridge: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.applyFont()
    }

    final class Controller: UIViewController {
        private var sizedItems = Set<ObjectIdentifier>()

        override func loadView() {
            view = UIView()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            applyFont()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.applyFont()
            }
        }

        func applyFont() {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let font = AnimeFont.tabBarUIFont(size: 10.5)
                let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                let windows = scenes.flatMap { $0.windows }
                var rootViews: [UIView] = windows.compactMap { $0.rootViewController?.view }
                if let ownView = self.view { rootViews.append(ownView) }
                var bars: [UITabBar] = []
                var visited = Set<ObjectIdentifier>()
                func walk(_ view: UIView) {
                    let id = ObjectIdentifier(view)
                    guard !visited.contains(id) else { return }
                    visited.insert(id)
                    if let bar = view as? UITabBar { bars.append(bar) }
                    for sub in view.subviews { walk(sub) }
                }
                rootViews.forEach(walk)
                for bar in bars {
                    for item in bar.items ?? [] {
                        item.setTitleTextAttributes([.font: font], for: .normal)
                        item.setTitleTextAttributes([.font: font], for: .selected)
                        let itemID = ObjectIdentifier(item)
                        if !sizedItems.contains(itemID) {
                            item.image = smallerTabIcon(item.image)
                            if item.selectedImage != nil {
                                item.selectedImage = smallerTabIcon(item.selectedImage)
                            }
                            sizedItems.insert(itemID)
                        }
                    }
                    let itemAppearance = UITabBarItemAppearance()
                    itemAppearance.normal.titleTextAttributes = [.font: font]
                    itemAppearance.selected.titleTextAttributes = [.font: font]
                    let appearance = bar.standardAppearance
                    appearance.stackedLayoutAppearance = itemAppearance
                    appearance.inlineLayoutAppearance = itemAppearance
                    appearance.compactInlineLayoutAppearance = itemAppearance
                    bar.standardAppearance = appearance
                    if let scrollAppearance = bar.scrollEdgeAppearance {
                        scrollAppearance.stackedLayoutAppearance = itemAppearance
                        scrollAppearance.inlineLayoutAppearance = itemAppearance
                        scrollAppearance.compactInlineLayoutAppearance = itemAppearance
                        bar.scrollEdgeAppearance = scrollAppearance
                    }
                    bar.setNeedsLayout()
                }
            }
        }

        /// 仅缩小底部 TabBar 图标，文字尺寸与字体保持不变
        private func smallerTabIcon(_ image: UIImage?) -> UIImage? {
            guard let image else { return nil }
            let config = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
            if let configured = image.applyingSymbolConfiguration(config) {
                return configured.withRenderingMode(.alwaysTemplate)
            }
            let size = CGSize(width: image.size.width * 0.82, height: image.size.height * 0.82)
            let renderer = UIGraphicsImageRenderer(size: size)
            let resized = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            return resized.withRenderingMode(.alwaysTemplate)
        }
    }
}
