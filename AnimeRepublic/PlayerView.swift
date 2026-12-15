import SwiftUI
import AVKit
import AVFoundation

struct PlayerView: View {
    let req: PlayRequest

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var addrs: [PlayAddr] = []
    @State private var current: PlayAddr?
    @State private var loading = true
    @State private var errorMsg: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let p = player {
                VideoPlayer(player: p)
                    .ignoresSafeArea()
            } else if loading {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.2)
                    Text("正在获取播放地址…")
                        .font(.footnote)
                        .foregroundStyle(.white)
                }
            } else if let err = errorMsg {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(.orange)
                    Text(err)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                    HStack(spacing: 12) {
                        Button("重试") {
                            Task { await load() }
                        }
                        .buttonStyle(.borderedProminent)
                        Button("返回") {
                            dismiss()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            VStack {
                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Text(req.title)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if !addrs.isEmpty {
                        Menu {
                            ForEach(addrs) { a in
                                Button {
                                    startPlay(a)
                                } label: {
                                    if current?.id == a.id {
                                        Label(a.displayName, systemImage: "checkmark")
                                    } else {
                                        Text(a.displayName)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(current?.displayName ?? "画质")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                Image(systemName: "chevron.down")
                                    .font(.caption2)
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Capsule())
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                Spacer()
            }
        }
        .statusBarHidden(true)
        .onAppear {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
        .task {
            await load()
        }
    }

    private func pickAddr(from list: [PlayAddr], want: String) -> PlayAddr? {
        guard let first = list.first else { return nil }
        if !want.isEmpty {
            let wantRank = APIClient.shared.qualityRank(want)
            if wantRank > 0 {
                for a in list {
                    if APIClient.shared.qualityRank(a.desc) <= wantRank {
                        return a
                    }
                }
            }
        }
        return first
    }

    @MainActor
    private func load() async {
        loading = true
        errorMsg = nil
        player = nil
        do {
            let token = try await APIClient.shared.episodeToken(vid: req.vid, play: req.play, ep: req.ep)
            if token.isEmpty {
                throw AnimeError.badResponse("未获取到播放令牌")
            }
            let list = try await APIClient.shared.playAddrs(token)
            if list.isEmpty {
                throw AnimeError.badResponse("未获取到可用播放地址")
            }
            addrs = list
            guard let pick = pickAddr(from: list, want: req.quality) else {
                throw AnimeError.badResponse("未找到匹配画质")
            }
            startPlay(pick)
            loading = false
        } catch {
            errorMsg = error.localizedDescription
            loading = false
        }
    }

    @MainActor
    private func startPlay(_ a: PlayAddr) {
        guard let url = URL(string: a.url) else {
            errorMsg = "播放地址无效"
            return
        }
        current = a
        let options: [String: Any] = [
            "AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": API_UA]
        ]
        let asset = AVURLAsset(url: url, options: options)
        let item = AVPlayerItem(asset: asset)
        let p = AVPlayer(playerItem: item)
        p.automaticallyWaitsToMinimizeStalling = true
        player = p
        p.play()
    }
}
