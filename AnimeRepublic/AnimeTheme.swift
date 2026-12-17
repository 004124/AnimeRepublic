import SwiftUI
import UIKit

enum AnimeColor {
    static let blue = Color(red: 0.10, green: 0.47, blue: 0.95)
    static let blueSoft = Color(red: 0.35, green: 0.62, blue: 1.0)
    static let purple = Color(red: 0.55, green: 0.36, blue: 0.96)
    static let orange = Color(red: 0.95, green: 0.55, blue: 0.15)
    static let green = Color(red: 0.13, green: 0.72, blue: 0.45)
    static let pink = Color(red: 0.95, green: 0.30, blue: 0.42)
}

struct AnimeBackground: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                RadialGradient(colors: [AnimeColor.blue.opacity(0.20), .clear],
                               center: .topLeading, startRadius: 0, endRadius: max(geo.size.width, geo.size.height) * 0.9)
                RadialGradient(colors: [AnimeColor.purple.opacity(0.14), .clear],
                               center: .bottomTrailing, startRadius: 0, endRadius: max(geo.size.width, geo.size.height) * 0.8)
            }
        }
        .ignoresSafeArea()
    }
}

struct AnimeCardModifier: ViewModifier {
    var padding: CGFloat = 14
    var corner: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color(uiColor: .secondarySystemGroupedBackground).opacity(0.86),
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

    func load(_ urlString: String, maxPixel: CGFloat = 600) async -> UIImage? {
        guard !urlString.isEmpty else { return nil }
        let safe = urlString.hasPrefix("http://") ? "https://" + urlString.dropFirst("http://".count) : urlString
        let cacheKey = "\(safe)#\(Int(maxPixel))" as NSString
        if let hit = cache.object(forKey: cacheKey) { return hit }
        let rawURL = URL(string: urlString)
        let safeURL = URL(string: safe) ?? rawURL
        guard let primaryURL = rawURL ?? safeURL else { return nil }

        // 微信公众号图床（mmbiz.qpic.cn）校验 Referer：带别的站点 Referer 会返回占位小图，
        // 必须用 mp.weixin.qq.com 或不带 Referer；两种都取，选像素更大的那张。
        let host = (safeURL ?? primaryURL).host?.lowercased() ?? ""
        if host == "mmbiz.qpic.cn" || host.hasSuffix(".mmbiz.qpic.cn") {
            var urls: [URL] = []
            if let safeURL { urls.append(safeURL) }
            if let rawURL, rawURL != safeURL { urls.append(rawURL) }
            var best: (image: UIImage, bytes: Int)?
            for candidate in urls {
                async let withWeChatReferer = fetch(candidate, referer: "https://mp.weixin.qq.com/")
                async let withoutReferer = fetch(candidate, referer: nil)
                let pair = await (withWeChatReferer, withoutReferer)
                for item in [pair.0, pair.1].compactMap({ $0 }) {
                    if let current = best {
                        let currentPixels = Self.pixelCount(current.image)
                        let newPixels = Self.pixelCount(item.image)
                        if newPixels > currentPixels || (newPixels == currentPixels && item.bytes > current.bytes) {
                            best = item
                        }
                    } else {
                        best = item
                    }
                }
            }
            if let best {
                let down = downscale(best.image, maxPixel: maxPixel)
                cache.setObject(down, forKey: cacheKey)
                return down
            }
            return nil
        }

        if let fetched = await fetch(primaryURL, referer: "https://www.cinemo.fun/") {
            let down = downscale(fetched.image, maxPixel: maxPixel)
            cache.setObject(down, forKey: cacheKey)
            return down
        }
        if safe != urlString, let url2 = URL(string: safe),
           let fetched = await fetch(url2, referer: nil) {
            let down = downscale(fetched.image, maxPixel: maxPixel)
            cache.setObject(down, forKey: cacheKey)
            return down
        }
        return nil
    }

    private func fetch(_ url: URL, referer: String?) async -> (image: UIImage, bytes: Int)? {
        var request = URLRequest(url: url)
        request.setValue(AnimeAPI.ua, forHTTPHeaderField: "User-Agent")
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
    let urlString: String
    var corner: CGFloat = 12
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Color.primary.opacity(0.07))
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(AnimeFont.s(size: 22, weight: .light))
                    .foregroundStyle(Color.primary.opacity(0.18))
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
