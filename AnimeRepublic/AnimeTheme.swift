import SwiftUI
import UIKit

enum AnimeColor {
    // 全局强调色 / 按钮点击高亮色 #2FC121
    static let blue = Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0)
    static let blueSoft = Color(red: 0.35, green: 0.62, blue: 1.0)
    static let purple = Color(red: 0.55, green: 0.36, blue: 0.96)
    static let orange = Color(red: 0.95, green: 0.55, blue: 0.15)
    static let green = Color(red: 0.13, green: 0.72, blue: 0.45)
    static let pink = Color(red: 0.95, green: 0.30, blue: 0.42)
}

struct AnimeBackground: View {
    var body: some View {
        Color(uiColor: .systemGroupedBackground)
            .ignoresSafeArea()
    }
}

struct AnimeCardModifier: ViewModifier {
    var padding: CGFloat = 14
    var corner: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.07), radius: 14, x: 0, y: 6)
    }
}

extension View {
    func animeCard(padding: CGFloat = 14, corner: CGFloat = 18) -> some View {
        modifier(AnimeCardModifier(padding: padding, corner: corner))
    }
}

/// 主按钮（蓝底白字胶囊）
struct AnimeMainButton: View {
    let title: String
    var icon: String? = nil
    var color: Color = AnimeColor.blue
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon).font(AnimeFont.s(size: 13, weight: .semibold))
                }
                Text(title).font(AnimeFont.s(size: 14, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(color.opacity(enabled ? 1 : 0.4), in: Capsule())
            .shadow(color: color.opacity(enabled ? 0.35 : 0), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 小胶囊标签
struct AnimeTag: View {
    let text: String
    var color: Color = AnimeColor.blue
    var body: some View {
        Text(text)
            .font(AnimeFont.s(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }
}

// MARK: - 图片加载（带 UA、内存缓存）

final class AnimeImageLoader {
    static let shared = AnimeImageLoader()
    private let cache = NSCache<NSString, UIImage>()
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    func cached(_ url: String) -> UIImage? { cache.object(forKey: url as NSString) }

    private static func clean(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return s }
        s = s.replacingOccurrences(of: "&amp;", with: "&")
        s = s.replacingOccurrences(of: "\\/", with: "/")
        return s
    }

    /// 返回按优先级排列的候选地址（保留原始 http，失败时再尝试 https；反之亦然）。
    private static func urlCandidates(_ raw: String) -> [String] {
        let s = clean(raw)
        if s.hasPrefix("data:image/") { return [s] }
        var out: [String] = []
        func add(_ value: String) {
            guard !value.isEmpty else { return }
            let encoded = value.hasPrefix("data:") ? value : AnimeURL.encode(value)
            if !out.contains(encoded) { out.append(encoded) }
        }
        if s.hasPrefix("//") {
            add("https:" + s)
            add("http:" + s)
        } else if s.hasPrefix("http://") {
            add(s)
            add("https://" + s.dropFirst("http://".count))
        } else if s.hasPrefix("https://") {
            add(s)
            add("http://" + s.dropFirst("https://".count))
        } else {
            add(s)
        }
        return out
    }

    private func cacheResult(_ image: UIImage, maxPixel: CGFloat, key: NSString) -> UIImage {
        let down = downscale(image, maxPixel: maxPixel)
        cache.setObject(down, forKey: key)
        return down
    }

    func load(_ urlString: String, maxPixel: CGFloat = 600) async -> UIImage? {
        let candidates = Self.urlCandidates(urlString)
        guard let safe = candidates.first, !safe.isEmpty else { return nil }
        let cacheKey = "\(safe)#\(Int(maxPixel))" as NSString
        if let hit = cache.object(forKey: cacheKey) { return hit }

        // data:image/... base64 内嵌图（部分规则源直接返回）
        if safe.hasPrefix("data:image/"), let comma = safe.firstIndex(of: ",") {
            let meta = String(safe[..<comma]).lowercased()
            let payload = String(safe[safe.index(after: comma)...])
            let data: Data?
            if meta.contains(";base64") {
                data = Data(base64Encoded: payload, options: .ignoreUnknownCharacters)
            } else {
                data = payload.removingPercentEncoding?.data(using: .utf8)
            }
            if let data, let image = UIImage(data: data) {
                return cacheResult(image, maxPixel: maxPixel, key: cacheKey)
            }
            return nil
        }

        let urls = candidates.compactMap { URL(string: $0) }
        guard let primaryURL = urls.first else { return nil }
        let host = primaryURL.host?.lowercased() ?? ""

        // 微信公众平台图床（mmbiz.qpic.cn / *.qpic.cn / *.qlogo.cn 等）会按 Referer 返回
        // 「此图片来自微信公众平台，未经允许不可引用」占位图，因此必须使用等价于
        // <meta name="referrer" content="never"> 的无 Referer 请求，并不能用占位图参与比较。
        let isWeChatHost = host == "mmbiz.qpic.cn"
            || host.hasSuffix(".mmbiz.qpic.cn")
            || host == "qpic.cn" || host.hasSuffix(".qpic.cn")
            || host == "qlogo.cn" || host.hasSuffix(".qlogo.cn")
        if isWeChatHost {
            // 先裸请求（无 Referer）拿原图；不带任何站点 Referer
            for url in urls {
                if let fetched = await fetch(url, referer: nil) {
                    return cacheResult(fetched.image, maxPixel: maxPixel, key: cacheKey)
                }
            }
            // 极少数图床要求微信域 Referer 时再兜底
            for url in urls {
                if let fetched = await fetch(url, referer: "https://mp.weixin.qq.com/") {
                    return cacheResult(fetched.image, maxPixel: maxPixel, key: cacheKey)
                }
            }
            return nil
        }

        // 其它图床：参考 meta referrer=never，优先无 Referer 裸请求；
        // 失败后再尝试同域 Referer / 站点 Referer（兼容防盗链图床与 http/https 候选）。
        var attempts: [(URL, String?)] = []
        for url in urls {
            attempts.append((url, nil))
        }
        if !host.isEmpty {
            for url in urls {
                attempts.append((url, "https://\(host)/"))
            }
        }
        for url in urls {
            attempts.append((url, "https://www.cinemo.fun/"))
        }
        for (url, referer) in attempts {
            if let fetched = await fetch(url, referer: referer) {
                return cacheResult(fetched.image, maxPixel: maxPixel, key: cacheKey)
            }
        }
        return nil
    }

    private func fetch(_ url: URL, referer: String?) async -> (image: UIImage, bytes: Int)? {
        var request = URLRequest(url: url)
        request.setValue(AnimeAPI.ua, forHTTPHeaderField: "User-Agent")
        request.setValue("image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        if let referer, !referer.isEmpty {
            request.setValue(referer, forHTTPHeaderField: "Referer")
        }
        guard let (data, _) = try? await session.data(for: request),
              let image = UIImage(data: data) else { return nil }
        return (image, data.count)
    }

    private static func pixelCount(_ image: UIImage) -> Int {
        if let cg = image.cgImage { return cg.width * cg.height }
        return Int(max(image.size.width, 0) * max(image.size.height, 0))
    }

    func clear() {
        cache.removeAllObjects()
    }

    private func downscale(_ image: UIImage, maxPixel: CGFloat) -> UIImage {
        let size = image.size
        let maxSide = max(size.width, size.height)
        guard maxSide > maxPixel, maxSide > 0 else { return image }
        let scale = maxPixel / maxSide
        let newSize = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

struct AnimeImage: View {
    /// 全站统一影片封面比例 3:4，避免不同来源图片把卡片撑高/拉宽。
    static let posterRatio: CGFloat = 3.0 / 4.0

    let urlString: String
    var corner: CGFloat = 12
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(Self.posterRatio, contentMode: .fit)
            .overlay {
                ZStack {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                    } else {
                        Image(systemName: "photo")
                            .font(AnimeFont.s(size: 22, weight: .light))
                            .foregroundStyle(Color.primary.opacity(0.18))
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .task(id: urlString) {
                if let hit = AnimeImageLoader.shared.cached(urlString) {
                    image = hit
                    return
                }
                image = await AnimeImageLoader.shared.load(urlString, maxPixel: 600)
            }
    }
}

// MARK: - Toast

final class AnimeToastCenter: ObservableObject {
    @Published var message: String?
    func show(_ text: String) {
        message = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            if self?.message == text { self?.message = nil }
        }
    }
}

struct AnimeToastModifier: ViewModifier {
    @EnvironmentObject var toast: AnimeToastCenter
    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let message = toast.message {
                Text(message)
                    .font(AnimeFont.s(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.82), in: Capsule())
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: toast.message)
    }
}

extension View {
    func animeToast() -> some View { modifier(AnimeToastModifier()) }
}

/// 高斯模糊半透明玻璃卡片（详情页用：透出海报模糊背景）
struct AnimeGlassCardModifier: ViewModifier {
    var padding: CGFloat = 14
    var corner: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.5), Color.white.opacity(0.08)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: 0.8)
            }
            .shadow(color: Color.black.opacity(0.12), radius: 14, x: 0, y: 6)
    }
}

extension View {
    func animeGlassCard(padding: CGFloat = 14, corner: CGFloat = 18) -> some View {
        modifier(AnimeGlassCardModifier(padding: padding, corner: corner))
    }
}

/// 详情页海报模糊背景：加载 64px 小图直接放大铺满（天然高斯模糊效果，几乎不占 GPU）
struct BlurredPosterBackground: View {
    let urlString: String
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                Color(uiColor: .systemBackground).opacity(0.50)
                LinearGradient(colors: [Color(uiColor: .systemBackground).opacity(0.18), Color(uiColor: .systemBackground).opacity(0.88)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
        .task(id: urlString) {
            image = await AnimeImageLoader.shared.load(urlString, maxPixel: 64)
        }
    }
}

// MARK: - iOS 26+ 原生 Liquid Glass 表面

extension View {
    /// 原生液态玻璃圆形表面（返回 / 关闭 / 收藏 / 分享等图标按钮）
    func animeGlassCircle(tint: Color? = nil, interactive: Bool = true) -> some View {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return self
            .glassEffect(glass, in: .circle)
            .overlay {
                Circle()
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 5)
    }
}

// MARK: - 统一圆形返回 / 关闭按钮

struct AnimeNavCircleButton: View {
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.92))
                .frame(width: 42, height: 42)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .animeGlassCircle()
    }
}

// MARK: - 液态玻璃胶囊（播放器控制层等）

struct AnimeGlassCapsuleBackground: View {
    var body: some View {
        Capsule()
            .fill(.clear)
            .glassEffect(.regular, in: .capsule)
            .overlay {
                Capsule()
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(color: Color.black.opacity(0.22), radius: 12, x: 0, y: 5)
    }
}
