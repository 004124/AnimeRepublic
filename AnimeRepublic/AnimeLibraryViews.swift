import SwiftUI

// MARK: - 收藏

struct AnimeFavoritesView: View {
    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("我的收藏")
                                    .font(.system(size: 26, weight: .heavy))
                                    .foregroundStyle(Color.primary)
                                Text(library.favorites.isEmpty ? "收藏的动漫会出现在这里" : "共 \(library.favorites.count) 部动漫")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                            }
                            Spacer()
                        }
                        .padding(.top, 4)

                        if library.favorites.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "heart")
                                    .font(.system(size: 36, weight: .light))
                                    .foregroundStyle(Color.primary.opacity(0.25))
                                Text("还没有收藏")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Color.primary.opacity(0.55))
                                Text("在动漫详情页点「收藏」即可加入")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.38))
                            }
                            .padding(.top, 90)
                        } else {
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(library.favorites) { fav in
                                    ZStack(alignment: .topLeading) {
                                        NavigationLink(value: fav.item) {
                                            AnimeGridCard(item: fav.item)
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            library.removeFavorite(fav.id)
                                            toast.show("已取消收藏")
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 9, weight: .bold))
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
                                            Label("取消收藏", systemImage: "heart.slash")
                                        }
                                    }
                                }
                            }
                        }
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
    }
}

// MARK: - 历史

struct AnimeHistoryView: View {
    @EnvironmentObject private var library: AnimeLibrary
    @EnvironmentObject private var toast: AnimeToastCenter
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("播放历史")
                                    .font(.system(size: 26, weight: .heavy))
                                    .foregroundStyle(Color.primary)
                                Text(library.history.isEmpty ? "看过的动漫会记录在这里" : "共 \(library.history.count) 条记录")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.45))
                            }
                            Spacer()
                            if !library.history.isEmpty {
                                Button {
                                    confirmClear = true
                                } label: {
                                    Text("清空")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(AnimeColor.pink)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(AnimeColor.pink.opacity(0.10), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 4)

                        if library.history.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.system(size: 36, weight: .light))
                                    .foregroundStyle(Color.primary.opacity(0.25))
                                Text("还没有播放记录")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Color.primary.opacity(0.55))
                                Text("随便点开一集动画，这里就会记住进度")
                                    .font(.system(size: 12))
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
                    .padding(.bottom, 120)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert("清空播放历史？", isPresented: $confirmClear) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) {
                    library.clearHistory()
                    toast.show("播放历史已清空")
                }
            } message: {
                Text("清空后无法恢复，收藏不受影响。")
            }
        }
    }

    private func itemFor(_ rec: WatchRecord) -> AnimeItem {
        AnimeItem(id: rec.animeId, name: rec.name, pic: rec.pic, remark: "", year: "", area: "")
    }

    private func historyRow(_ rec: WatchRecord) -> some View {
        HStack(spacing: 10) {
            NavigationLink {
                AnimeDetailView(item: itemFor(rec), autoResume: true)
            } label: {
                HStack(spacing: 12) {
                    AnimeImage(urlString: rec.pic, corner: 10)
                        .frame(width: 62, height: 82)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(rec.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.92))
                            .lineLimit(1)
                        Text("看到 第 \(rec.episode + 1) 集 · \(rec.residualText)")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.primary.opacity(0.5))
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            AnimeTag(text: rec.sourceName, color: AnimeColor.blue)
                            Text("继续观看")
                                .font(.system(size: 11.5, weight: .semibold))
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
                        .font(.system(size: 12, weight: .semibold))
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
                    .font(.system(size: 10, weight: .bold))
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
    @State private var confirmClear = false

    var body: some View {
        ZStack {
            AnimeBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("设置")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(Color.primary)
                        Text("关于、缓存与数据")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.45))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)

                    // 关于
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(LinearGradient(colors: [AnimeColor.blue, AnimeColor.purple],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                                Image(systemName: "play.fill")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            .frame(width: 54, height: 54)

                            VStack(alignment: .leading, spacing: 3) {
                                Text("动漫共和国")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(Color.primary)
                                Text("版本 1.0.2 (3)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.primary.opacity(0.5))
                            }
                            Spacer()
                        }

                        Divider().overlay(Color.primary.opacity(0.08))

                        VStack(alignment: .leading, spacing: 4) {
                            Text("功能")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(AnimeColor.blue)
                            Text("日漫 / 国漫 / 剧场版 / 美漫 / 特摄 / 少儿 / 动态漫 分类浏览；按类型、地区、年份、排序筛选；搜索；多线路与画质切换（4K / 1080P 等）；在线播放；自动连播下一集；倍速播放（0.5x – 2x）；收藏与播放历史（自动记忆进度、断点续播）。")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.66))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .animeCard(padding: 14, corner: 20)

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

                        Divider().overlay(Color.primary.opacity(0.08)).padding(.leading, 46)

                        Button {
                            AnimeImageLoader.shared.clear()
                            URLCache.shared.removeAllCachedResponses()
                            toast.show("封面缓存已清除")
                        } label: {
                            settingsRow(icon: "photo.stack.fill", color: AnimeColor.orange,
                                        title: "清除封面缓存", detail: "")
                        }
                        .buttonStyle(.plain)
                    }
                    .animeCard(padding: 4, corner: 18)

                    // 免责声明
                    VStack(alignment: .leading, spacing: 6) {
                        Label("免责声明", systemImage: "exclamationmark.shield.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(AnimeColor.orange)
                        Text("本应用为第三方开源客户端，所有影片信息、播放地址均由第三方接口（漫国动漫 / bkbfdm.cenmo.fun、播放服务 jxbfdm.cenmo.fun）提供，本应用不存储、不分发任何视频内容。影片版权归原作者及版权方所有，仅供个人学习与交流使用，请勿用于任何商业用途。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.primary.opacity(0.55))
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .animeCard(padding: 14, corner: 18)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 120)
            }
        }
        .alert("清空播放历史？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                library.clearHistory()
                toast.show("播放历史已清空")
            }
        } message: {
            Text("清空后无法恢复，收藏不受影响。")
        }
    }

    private func settingsRow(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.88))
            Spacer()
            if !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.4))
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.25))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}
