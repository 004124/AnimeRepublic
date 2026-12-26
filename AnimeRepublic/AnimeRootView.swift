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

    private func sync() {
        let hidden = !tokens.isEmpty
        if dockHidden != hidden {
            DispatchQueue.main.async {
                if self.dockHidden != hidden {
                    self.dockHidden = hidden
                }
            }
        }
    }
}

enum AnimeTab: String, CaseIterable, Identifiable {
    case home
    case more
    case live
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return L("首页")
        case .more: return L("发现")
        case .live: return L("直播")
        case .settings: return L("我的")
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .live: return "tv.fill"
        case .more: return "square.grid.2x2.fill"
        case .settings: return "person.crop.circle.fill"
        }
    }
}

struct AnimeRootView: View {
    @State private var tab: AnimeTab = .home
    @State private var keyboardShown = false
    @State private var showMusicPlayer = false
    @State private var showNoticesFromPopup = false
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

            ZStack {
                AnimeHomeView()
                    .opacity(tab == .home ? 1 : 0)
                    .allowsHitTesting(tab == .home)

                AnimeLiveView()
                    .opacity(tab == .live ? 1 : 0)
                    .allowsHitTesting(tab == .live)

                AnimeMoreView()
                    .opacity(tab == .more ? 1 : 0)
                    .allowsHitTesting(tab == .more)

                AnimeSettingsView()
                    .opacity(tab == .settings ? 1 : 0)
                    .allowsHitTesting(tab == .settings)
            }

            if !chrome.dockHidden {
                VStack(spacing: 6) {
                    if music.hasSession && !dockState.compact {
                        MusicMiniPlayerView(vm: music) {
                            showMusicPlayer = true
                        }
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.horizontal, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    ZStack(alignment: .bottomTrailing) {
                        AnimeTabBar(selection: $tab, hasUnreadNotices: remoteStore.hasUnreadNotice || remoteStore.remoteSupportUnread > 0)
                            .padding(.horizontal, 12)
                        if music.hasSession && dockState.compact {
                            MusicMiniPlayerCircle(vm: music) {
                                showMusicPlayer = true
                            }
                            .padding(.trailing, 18)
                            .padding(.bottom, 12)
                            .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
                .environment(\.layoutDirection, .leftToRight)
                .opacity(keyboardShown ? 0 : 1)
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.spring(response: 0.32, dampingFraction: 0.86), value: music.hasSession)
                .animation(.spring(response: 0.30, dampingFraction: 0.86), value: dockState.compact)
            }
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
        .animation(.easeInOut(duration: 0.2), value: chrome.dockHidden)
        .animation(.easeInOut(duration: 0.2), value: remoteStore.isDeviceBlocked)
        .animation(.easeInOut(duration: 0.25), value: remoteStore.activePopupNotice?.id)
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
        }
        .onChange(of: launchState.splashFinished) { finished in
            if finished {
                SubscriptionStore.shared.beginPopupSession()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            if launchState.splashFinished {
                SubscriptionStore.shared.beginPopupSession()
            }
            SubscriptionStore.shared.refreshRemoteConfig(force: true)
            Task { await UserProfileStore.shared.refresh() }
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .environment(\.font, AnimeFont.s(size: 15))
        .id(langRaw)
        .animeToast()
        .environmentObject(library)
        .environmentObject(toast)
        .environmentObject(SubscriptionStore.shared)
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

struct AnimeTabBar: View {
    @Binding var selection: AnimeTab
    var hasUnreadNotices: Bool = false
    @Namespace private var dockNamespace

    private let barHeight: CGFloat = 64
    private let pillInset: CGFloat = 6
    @State private var dockWidth: CGFloat = 0
    @State private var dragStartIndex: CGFloat?
    @State private var dragTranslation: CGFloat = 0

    var body: some View {
        GlassEffectContainer(spacing: 16) {
            ZStack(alignment: .leading) {
                // 底部玻璃托盘
                Capsule(style: .continuous)
                    .fill(.clear)
                    .frame(maxWidth: .infinity)
                    .frame(height: barHeight)
                    .glassEffect(.regular, in: .capsule)
                    .glassEffectID("dock.background", in: dockNamespace)

                // 选中项的玻璃滑块，切换页签时在托盘内融合移动
                GeometryReader { proxy in
                    let tabCount = CGFloat(max(AnimeTab.allCases.count, 1))
                    let slotWidth = max((proxy.size.width - pillInset * 2) / tabCount, 1)
                    let index = CGFloat(AnimeTab.allCases.firstIndex(of: selection) ?? 0)
                    let baseIndex = dragStartIndex ?? index
                    let overscroll = 0.18
                    let minTranslation = -slotWidth * baseIndex
                    let maxTranslation = slotWidth * (tabCount - 1 - baseIndex)
                    let rawTranslation = dragStartIndex == nil ? 0 : dragTranslation
                    let resolvedTranslation: CGFloat = {
                        if rawTranslation < minTranslation {
                            return minTranslation + (rawTranslation - minTranslation) * overscroll
                        }
                        if rawTranslation > maxTranslation {
                            return maxTranslation + (rawTranslation - maxTranslation) * overscroll
                        }
                        return rawTranslation
                    }()
                    Capsule(style: .continuous)
                        .fill(.clear)
                        .frame(width: slotWidth, height: barHeight - pillInset * 2)
                        .glassEffect(.regular.tint(Color.white.opacity(0.20)).interactive(), in: .capsule)
                        .glassEffectID("dock.selection", in: dockNamespace)
                        .offset(x: pillInset + slotWidth * baseIndex + resolvedTranslation, y: pillInset)
                        .animation(
                            dragStartIndex == nil
                                ? .spring(response: 0.34, dampingFraction: 0.76)
                                : .interactiveSpring(response: 0.24, dampingFraction: 0.86),
                            value: selection
                        )
                        .onAppear { dockWidth = proxy.size.width }
                        .onChange(of: proxy.size.width) { _, newWidth in dockWidth = newWidth }
                }

                HStack(spacing: 0) {
                    ForEach(AnimeTab.allCases) { item in
                        tabButton(item)
                    }
                }
                .frame(height: barHeight)
            }
            .frame(height: barHeight)
            .shadow(color: Color.black.opacity(0.24), radius: 16, x: 0, y: 8)
            .contentShape(Capsule(style: .continuous))
            .simultaneousGesture(dockDragGesture)
        }
        .padding(.bottom, 6)
        // 维吾尔语 RTL 下仍保持 Dock 按钮位置不变（首页/发现/直播/设置）
        .environment(\.layoutDirection, .leftToRight)
    }

    private var dockDragGesture: some Gesture {
        LongPressGesture(minimumDuration: 0.18)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
            .onChanged { value in
                switch value {
                case .first(true):
                    beginDockDrag()
                case .second(true, let drag?):
                    beginDockDrag()
                    dragTranslation = drag.translation.width
                    updateSelectionWhileDragging()
                default:
                    break
                }
            }
            .onEnded { value in
                if case .second(true, let drag?) = value {
                    beginDockDrag()
                    dragTranslation = drag.translation.width
                    updateSelectionWhileDragging()
                }
                withAnimation(.spring(response: 0.34, dampingFraction: 0.74)) {
                    dragStartIndex = nil
                    dragTranslation = 0
                }
            }
    }

    private func beginDockDrag() {
        guard dragStartIndex == nil else { return }
        dragStartIndex = CGFloat(AnimeTab.allCases.firstIndex(of: selection) ?? 0)
        dragTranslation = 0
    }

    private func updateSelectionWhileDragging() {
        guard let baseIndex = dragStartIndex, dockWidth > 0 else { return }
        let count = CGFloat(max(AnimeTab.allCases.count, 1))
        let slotWidth = max((dockWidth - pillInset * 2) / count, 1)
        let target = Int((baseIndex + dragTranslation / slotWidth).rounded())
        let clamped = min(max(target, 0), AnimeTab.allCases.count - 1)
        let newTab = AnimeTab.allCases[clamped]
        if newTab != selection {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                selection = newTab
            }
        }
    }

    @ViewBuilder
    private func tabButton(_ item: AnimeTab) -> some View {
        let isSelected = selection == item
        Button {
            guard !isSelected else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                selection = item
            }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: isSelected ? item.icon : item.icon.replacingOccurrences(of: ".fill", with: ""))
                        .font(AnimeFont.s(size: 17, weight: .semibold))
                        .frame(width: 24, height: 20)
                    if item == .settings && hasUnreadNotices {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(Color.black.opacity(0.45), lineWidth: 1))
                            .offset(x: 2, y: -2)
                    }
                }
                Text(item.title)
                    .font(AnimeFont.s(size: 10.5, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary.opacity(0.55))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.2), value: isSelected)
    }
}
