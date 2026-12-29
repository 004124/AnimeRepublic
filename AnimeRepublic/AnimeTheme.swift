import SwiftUI
import Kingfisher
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
    private init() {}

    func cached(_ urlString: String) -> UIImage? {
        guard let safe = Self.urlCandidates(urlString).first, !safe.isEmpty else { return nil }
        return ImageCache.default.retrieveImageInMemoryCache(forKey: safe)
    }

    private static func clean(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return s }
        s = s.replacingOccurrences(of: "&amp;", with: "&")
        s = s.replacingOccurrences(of: "\\/", with: "/")
        return s
    }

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

    func load(_ urlString: String, maxPixel: CGFloat = 600) async -> UIImage? {
        let candidates = Self.urlCandidates(urlString)
        guard let first = candidates.first, !first.isEmpty else { return nil }
        if first.hasPrefix("data:image/"), let comma = first.firstIndex(of: ",") {
            let meta = String(first[..<comma]).lowercased()
            let payload = String(first[first.index(after: comma)...])
            let data: Data?
            if meta.contains(";base64") {
                data = Data(base64Encoded: payload, options: .ignoreUnknownCharacters)
            } else {
                data = payload.removingPercentEncoding?.data(using: .utf8)
            }
            if let data { return UIImage(data: data) }
            return nil
        }
        for candidate in candidates {
            guard let url = URL(string: candidate) else { continue }
            do {
                let result: RetrieveImageResult = try await withCheckedThrowingContinuation { cont in
                    KingfisherManager.shared.retrieveImage(with: url, options: [.cacheOriginalImage, .backgroundDecode]) { result in
                        switch result {
                        case .success(let value): cont.resume(returning: value)
                        case .failure(let error): cont.resume(throwing: error)
                        }
                    }
                }
                return result.image
            } catch {
                continue
            }
        }
        return nil
    }

    func clear() {
        ImageCache.default.clearMemoryCache()
        ImageCache.default.clearDiskCache()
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

// MARK: - 统一圆形返回 / 关闭按钮

struct AnimeNavCircleButton: View {
    let icon: String
    var liquidGlass: Bool = false
    let action: () -> Void

    @ViewBuilder
    var body: some View {
        if liquidGlass {
            Button(action: action) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassCompat(in: .circle)
            .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 5)
        } else {
            Button(action: action) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.86))
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - 液态玻璃胶囊（播放器控制层等）

struct AnimeGlassCapsuleBackground: View {
    var body: some View {
        Capsule()
            .fill(.clear)
            .glassCompat(in: Capsule())
            .shadow(color: Color.black.opacity(0.22), radius: 12, x: 0, y: 5)
    }
}


extension View {
    @ViewBuilder
    func glassCompat<S: Shape>(in shape: S, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let tint = tint {
                self.glassEffect(.regular.tint(tint), in: shape)
            } else {
                self.glassEffect(.regular.interactive(), in: shape)
            }
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.white.opacity(0.14), lineWidth: 0.8))
        }
    }
}

extension View {
    @ViewBuilder
    func compatZeroTopContentMargin() -> some View {
        if #available(iOS 17.0, *) {
            self.contentMargins(.top, 0, for: .scrollContent)
        } else {
            self
        }
    }
}

func animeGridColumns(_ size: UserInterfaceSizeClass?) -> [GridItem] {
    let count = size == .regular ? 5 : 3
    return Array(repeating: GridItem(.flexible(), spacing: 10), count: count)
}
