import SwiftUI
import UIKit
import WebKit

// MARK: - 远程开屏页（后台配置：自定义图片 / 自定义 HTML，右上角 3 秒倒计时可跳过）

struct RemoteSplashView: View {
    let notice: RemoteNotice
    var onFinish: () -> Void

    @State private var remaining = 3
    @State private var finished = false

    private var topSafeInset: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first?.safeAreaInsets.top ?? 47
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            splashContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .ignoresSafeArea()

            Button {
                finish()
            } label: {
                Text("\(L("跳过")) \(max(remaining, 0))")
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.55), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            .contentShape(Capsule())
            .padding(.top, topSafeInset + 8)
            .padding(.trailing, 16)
        }
        .ignoresSafeArea()
        .task(id: notice.id) {
            await runCountdown()
        }
    }

    @ViewBuilder
    private var splashContent: some View {
        if let urlString = notice.splashImageURL, let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    Color.black
                case .empty:
                    ZStack {
                        Color.black
                        ProgressView().tint(.white)
                    }
                @unknown default:
                    Color.black
                }
            }
        } else if let html = notice.splashHTML {
            RemoteSplashWebView(html: html)
        } else {
            Color.black
        }
    }

    @MainActor
    private func runCountdown() async {
        remaining = 3
        finished = false
        for _ in 0..<3 {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if Task.isCancelled { return }
            remaining -= 1
            if remaining <= 0 {
                finish()
                return
            }
        }
    }

    @MainActor
    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }
}

private struct RemoteSplashWebView: UIViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.showsHorizontalScrollIndicator = false
        web.navigationDelegate = context.coordinator
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        guard context.coordinator.loadedHTML != html else { return }
        context.coordinator.loadedHTML = html
        let base = URL(string: "https://ab.tizkornews.top/remote-config/")
        web.loadHTMLString(html, baseURL: base)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedHTML: String?
    }
}

// MARK: - 开屏动画

final class AppLaunchState: ObservableObject {
    static let shared = AppLaunchState()
    @Published var splashFinished = false
}

struct AnimeSplashView: View {
    var onFinished: () -> Void

    @State private var logoIn = false
    @State private var titleIn = false
    @State private var glowPulse = false
    @State private var twinkle = false

    private let stars: [(x: CGFloat, y: CGFloat, size: CGFloat, delay: Double)] = [
        (0.14, 0.16, 5, 0.0), (0.82, 0.12, 7, 0.2), (0.24, 0.30, 4, 0.5),
        (0.72, 0.27, 4, 0.1), (0.12, 0.44, 3, 0.7), (0.88, 0.40, 5, 0.3),
        (0.30, 0.10, 3, 0.4), (0.66, 0.07, 4, 0.6), (0.08, 0.64, 4, 0.25),
        (0.92, 0.58, 3, 0.45), (0.20, 0.74, 3, 0.15), (0.78, 0.72, 4, 0.55)
    ]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 背景：深色中性渐变（无绿色元素）
                LinearGradient(colors: [Color(red: 0.02, green: 0.02, blue: 0.03),
                                        Color(red: 0.07, green: 0.07, blue: 0.09),
                                        Color(red: 0.15, green: 0.15, blue: 0.18)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()

                // 图标后方白色光晕
                RadialGradient(colors: [Color.white.opacity(0.42), .clear],
                               center: .center, startRadius: 10, endRadius: geo.size.width * 0.85)
                    .blur(radius: 30)
                    .scaleEffect(glowPulse ? 1.15 : 0.92)
                    .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: glowPulse)
                    .ignoresSafeArea()

                // 星光
                ForEach(Array(stars.enumerated()), id: \.offset) { index, star in
                    Image(systemName: index % 2 == 0 ? "sparkle" : "star.fill")
                        .font(AnimeFont.s(size: star.size, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .position(x: geo.size.width * star.x, y: geo.size.height * star.y)
                        .opacity(twinkle ? 0.9 : 0.25)
                        .scaleEffect(twinkle ? 1.0 : 0.6)
                        .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true).delay(star.delay), value: twinkle)
                }

                VStack(spacing: 22) {
                    Spacer()

                    ZStack {
                        // 图标
                        Image("AppLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 124, height: 124)
                            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 30, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                            }
                            .shadow(color: Color.white.opacity(0.45), radius: 30, x: 0, y: 8)
                            .scaleEffect(logoIn ? 1.0 : 0.45)
                            .opacity(logoIn ? 1 : 0)
                            .rotation3DEffect(.degrees(logoIn ? 0 : -35), axis: (x: 0, y: 1, z: 0))
                    }

                    VStack(spacing: 8) {
                        Text("Greasy TV")
                            .font(AnimeFont.s(size: 34, weight: .heavy))
                            .foregroundStyle(.white)
                            .shadow(color: Color.white.opacity(0.22), radius: 12, x: 0, y: 3)
                        Text(L("海量影视 · 高清在线播放"))
                            .font(AnimeFont.s(size: 14, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.64))
                            .tracking(1.5)
                    }
                    .offset(y: titleIn ? 0 : 24)
                    .opacity(titleIn ? 1 : 0)

                    Spacer()

                    Text("GREASY TV")
                        .font(AnimeFont.s(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .tracking(3)
                        .padding(.bottom, 26)
                        .opacity(titleIn ? 1 : 0)
                }
            }
        }
        .onAppear {
            glowPulse = true
            twinkle = true
            withAnimation(.spring(response: 0.65, dampingFraction: 0.68).delay(0.1)) {
                logoIn = true
            }
            withAnimation(.easeOut(duration: 0.55).delay(0.55)) {
                titleIn = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.3) {
                DispatchQueue.main.async { onFinished() }
            }
        }
    }
}

// MARK: - 用户协议与隐私政策（启动门槛）

struct AnimeLaunchContainer: View {
    @AppStorage("anime.termsAgreed") private var agreed = false
    @State private var showSplash = true

    var body: some View {
        ZStack {
            if agreed {
                AnimeRootView()
                    .transition(.opacity)
            } else {
                AnimeTermsGateView(onAgree: {
                    withAnimation(.easeInOut(duration: 0.35)) { agreed = true }
                })
                    .transition(.opacity)
            }

            if showSplash {
                AnimeSplashView {
                    withAnimation(.easeOut(duration: 0.45)) { showSplash = false }
                    // 开屏动画完全淡出后再允许启动弹窗出现与响铃
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        AppLaunchState.shared.splashFinished = true
                    }
                }
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct AnimeTermsGateView: View {
    var onAgree: () -> Void

    @State private var declined = false
    @State private var checked = false
    @State private var showContent = false

    var body: some View {
        ZStack {
            AnimeBackground()
            VStack(spacing: 0) {
                // 顶部标题
                VStack(spacing: 8) {
                    Image("AppLogo")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: AnimeColor.blue.opacity(0.3), radius: 8, x: 0, y: 4)
                    Text(L("用户协议与隐私政策"))
                        .font(AnimeFont.s(size: 21, weight: .bold))
                        .foregroundStyle(Color.primary)
                    Text(L("请仔细阅读以下条款，同意后方可进入Greasy TV"))
                        .font(AnimeFont.s(size: 12))
                        .foregroundStyle(Color.primary.opacity(0.5))
                }
                .padding(.top, 26)
                .padding(.bottom, 14)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        termsSection(title: "用户协议", items: [
                            ("一、服务说明", "Greasy TV 是一款第三方影视 / 动漫 / 直播 / 音乐聚合客户端，提供分类浏览、搜索、收藏、播放历史、在线播放、直播与音乐播放等功能。本应用不存储、不制作、不分发任何视频或音频内容，所有影片信息、播放地址与音乐数据均来自第三方公开接口或你自行添加的订阅源，本应用仅作信息展示与播放工具。"),
                            ("二、使用规范", "本应用仅供个人学习、研究与交流使用。你承诺不将本应用用于任何商业用途、批量抓取、传播违法或侵权内容，不进行任何破坏或干扰第三方服务的行为。因使用本应用产生的全部责任由使用者自行承担。"),
                            ("三、知识产权", "应用内展示的影视、动漫、音乐作品、海报、封面、名称等版权归原作者及版权方所有。若你认为相关内容侵犯了你的合法权益，可通过「设置 → 开发者」联系，我们会尽快处理。"),
                            ("四、服务变更与免责", "第三方接口与用户添加的订阅源可能随时变更、限流或停止服务，导致搜索、播放、直播、音乐等功能中断，本应用不对此作任何承诺。本应用按「现状」提供，不对使用或无法使用造成的直接或间接损失负责。"),
                            ("五、协议更新", "本协议可能随版本更新调整，更新后会在启动时重新提示；拒绝接受新条款可选择不同意并退出。")
                        ])

                        termsSection(title: "隐私政策", items: [
                            ("一、我们收集什么", "本应用不收集、不上传你的姓名、手机号、邮箱、定位、通讯录等任何个人信息；不包含广告 SDK、统计 SDK，不进行行为追踪。"),
                            ("二、仅保存在本机的数据", "收藏记录、播放历史（含观看进度与音乐播放记录）、搜索历史、外观设置、订阅配置与协议同意状态仅保存在你设备本机的应用沙盒（UserDefaults）中，卸载应用即全部清除，不会上传到任何服务器。"),
                            ("三、网络访问说明", "浏览、搜索、播放、直播、听歌及查看封面时，会向内置接口（如 bkbfdm.cenmo.fun、jxbfdm.cenmo.fun、www.zoqlan.com、app.api.basbas.cc、wapi.kuwo.cn、mlyric.kuwo.cn 等）、你自行添加的 TVBox / 直播订阅源及第三方媒体 CDN 发送请求，请求中可能包含搜索关键词、影片编号、集数、歌曲编号、播放令牌与必要的请求头；赞赏页会加载第三方图片。除上述外不向任何服务器发送数据。"),
                            ("四、权限说明", "本应用不申请相机、麦克风、定位、通讯录权限。相册写入权限仅在你点击「赞赏开发者」保存赞赏码时使用；打开其他应用（QQ）仅在你点击「开发者」时触发。"),
                            ("五、数据安全与联系", "本机数据保存在应用沙盒内，由系统沙盒机制保护。若你对本政策有疑问，或需要投诉侵权内容，可通过「设置 → 开发者」联系我们。")
                        ])

                        Text(L("条款版本 v1.1 · 更新日期 2026-12-18"))
                            .font(AnimeFont.s(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.35))
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 2)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
                .opacity(showContent ? 1 : 0)
                .onAppear {
                    withAnimation(.easeOut(duration: 0.4).delay(2.2)) { showContent = true }
                }

                // 底部按钮区
                VStack(spacing: 10) {
                    Button {
                        onAgree()
                    } label: {
                        Text(L("同意并进入"))
                            .font(AnimeFont.s(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(AnimeColor.blue, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .shadow(color: AnimeColor.blue.opacity(0.35), radius: 10, x: 0, y: 5)
                    }
                    .buttonStyle(.plain)

                    Button {
                        declined = true
                    } label: {
                        Text(L("不同意"))
                            .font(AnimeFont.s(size: 14, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.5))
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 18)
                .background(.ultraThinMaterial)
            }
        }
        .alert(L("需要同意协议才能进入"), isPresented: $declined) {
            Button(L("重新阅读"), role: .cancel) {}
        } message: {
            Text(L("使用Greasy TV需要先阅读并同意《用户协议》和《隐私政策》。如果你不同意，请退出应用。"))
        }
    }

    private func termsSection(title: String, items: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(AnimeFont.s(size: 15, weight: .bold))
                .foregroundStyle(AnimeColor.blue)
                .frame(maxWidth: .infinity, alignment: .leading)

            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.0)
                        .font(AnimeFont.s(size: 13, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.85))
                    Text(item.1)
                        .font(AnimeFont.s(size: 12))
                        .foregroundStyle(Color.primary.opacity(0.62))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .animeCard(padding: 14, corner: 18)
    }
}
