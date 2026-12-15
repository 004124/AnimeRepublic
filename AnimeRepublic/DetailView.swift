import SwiftUI

struct DetailView: View {
    let item: VideoItem

    @State private var detail: VideoDetail?
    @State private var lines: [SourceLine] = []
    @State private var selectedLineId: String = ""
    @State private var loading = true
    @State private var probing = false
    @State private var errorMsg: String?
    @State private var playing: PlayRequest?

    private var selectedLine: SourceLine? {
        lines.first { $0.id == selectedLineId } ?? lines.first
    }

    var body: some View {
        ScrollView {
            if loading {
                ProgressView("加载中…")
                    .padding(.top, 80)
            } else if let err = errorMsg, detail == nil {
                VStack(spacing: 12) {
                    Text(err)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("重试") { Task { await load() } }
                        .buttonStyle(.bordered)
                }
                .padding(.top, 80)
                .padding(.horizontal, 30)
            } else if let d = detail {
                VStack(alignment: .leading, spacing: 16) {
                    headerSection(d)
                    if !d.content.isEmpty {
                        infoSection(title: "简介", text: d.content)
                    }
                    lineSection
                    episodeSection(d)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await load()
        }
        .fullScreenCover(item: $playing) { req in
            PlayerView(req: req)
        }
    }

    private func headerSection(_ d: VideoDetail) -> some View {
        HStack(alignment: .top, spacing: 14) {
            PosterImage(url: d.pic.isEmpty ? item.pic : d.pic)
                .frame(width: 108, height: 144)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(d.name)
                    .font(.title3)
                    .fontWeight(.bold)
                    .lineLimit(3)
                let meta = [d.year, d.area, d.remarks].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if !d.type.isEmpty {
                    Text(d.type.replacingOccurrences(of: ",", with: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if !d.director.isEmpty {
                    Text("导演：\(d.director)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if !d.actor.isEmpty {
                    Text("声优：\(d.actor)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func infoSection(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private var lineSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("播放线路")
                    .font(.headline)
                if probing {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("正在探测画质…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if lines.isEmpty {
                Text("暂无可用线路")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(lines) { line in
                            ChipButton(title: line.name, selected: line.id == (selectedLine?.id ?? "")) {
                                selectedLineId = line.id
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func episodeSection(_ d: VideoDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("选集")
                    .font(.headline)
                if let line = selectedLine {
                    Text("\(line.name) · \(line.eps.count) 集")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            if let line = selectedLine {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8)], spacing: 8) {
                    ForEach(Array(line.eps.enumerated()), id: \.offset) { idx, ep in
                        Button {
                            playing = PlayRequest(
                                vid: d.id,
                                play: line.play,
                                ep: ep,
                                quality: line.quality,
                                title: "\(d.name) · \(ep)"
                            )
                        } label: {
                            Text(ep)
                                .font(.footnote)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .padding(.horizontal, 4)
                                .background(Color.secondary.opacity(0.13))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    @MainActor
    private func load() async {
        loading = true
        errorMsg = nil
        do {
            let d = try await APIClient.shared.fetchDetail(item.id)
            detail = d
            if let d = d {
                lines = d.parts.map {
                    SourceLine(id: "\($0.play)-base",
                               name: $0.playZh,
                               play: $0.play,
                               quality: "",
                               eps: $0.eps)
                }
                selectedLineId = lines.first?.id ?? ""
            }
            loading = false
            if let d = d {
                await probeLines(d)
            }
        } catch {
            errorMsg = error.localizedDescription
            loading = false
        }
    }

    @MainActor
    private func probeLines(_ d: VideoDetail) async {
        if d.parts.isEmpty { return }
        probing = true
        var newLines: [SourceLine] = []
        for part in d.parts {
            let quals = await APIClient.shared.probeQuals(vid: d.id, play: part.play, eps: part.eps)
            if quals.isEmpty {
                newLines.append(SourceLine(id: "\(part.play)-base",
                                           name: part.playZh,
                                           play: part.play,
                                           quality: "",
                                           eps: part.eps))
            } else {
                for q in quals {
                    let name = d.parts.count == 1 ? "共和国 · \(q)" : "\(part.playZh) · \(q)"
                    newLines.append(SourceLine(id: "\(part.play)-\(q)",
                                               name: name,
                                               play: part.play,
                                               quality: q,
                                               eps: part.eps))
                }
            }
        }
        if !newLines.isEmpty {
            let prev = selectedLine
            lines = newLines
            if let prev = prev {
                if let same = newLines.first(where: { $0.play == prev.play && $0.quality == prev.quality }) {
                    selectedLineId = same.id
                } else if let samePlay = newLines.first(where: { $0.play == prev.play }) {
                    selectedLineId = samePlay.id
                } else {
                    selectedLineId = newLines.first?.id ?? ""
                }
            } else {
                selectedLineId = newLines.first?.id ?? ""
            }
        }
        probing = false
    }
}
