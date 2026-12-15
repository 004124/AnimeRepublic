import SwiftUI

let animeAccent = Color(red: 0.93, green: 0.33, blue: 0.45)

struct PosterImage: View {
    let url: String

    var body: some View {
        GeometryReader { geo in
            AsyncImage(url: URL(string: url)) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure(_):
                    placeholder
                @unknown default:
                    placeholder
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .background(Color.secondary.opacity(0.12))
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.16, green: 0.19, blue: 0.34),
                                    Color(red: 0.38, green: 0.18, blue: 0.38)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "play.tv.fill")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.55))
        }
    }
}

struct VideoCard: View {
    let item: VideoItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                Color.clear
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .overlay(PosterImage(url: item.pic))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                if !item.remarks.isEmpty {
                    Text(item.remarks)
                        .font(.caption2)
                        .fontWeight(.medium)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Capsule())
                        .padding(6)
                }
            }
            Text(item.name)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            let sub = [item.year, item.area].filter { !$0.isEmpty }.joined(separator: " · ")
            if !sub.isEmpty {
                Text(sub)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

struct VideoGrid: View {
    let items: [VideoItem]

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(items) { item in
                NavigationLink(value: item) {
                    VideoCard(item: item)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct ChipButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .fontWeight(selected ? .semibold : .regular)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(selected ? animeAccent : Color.secondary.opacity(0.15))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

extension View {
    func cardBackground() -> some View {
        self.padding(12)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
