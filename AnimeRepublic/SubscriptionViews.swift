import SwiftUI

// MARK: - 订阅管理

struct SubscriptionManagementView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var toast: AnimeToastCenter
    @Environment(\.dismiss) private var dismiss

    @State private var showAdd = false
    @State private var refreshingID: String?
    @State private var confirmDelete: TVBoxSubscription?
    @State private var editingSub: TVBoxSubscription?

    var body: some View {
        ZStack {
            AnimeBackground()
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 12) {
                    subscriptionCountCard
                    addCard
                    if store.subscriptions.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "square.stack.3d.up")
                                .font(AnimeFont.s(size: 26, weight: .light))
                                .foregroundStyle(Color.primary.opacity(0.28))
                            Text("还没有自定义订阅")
                                .font(AnimeFont.s(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.55))
                            Text("点上方「添加订阅」填写 JSON 链接或粘贴 JSON，添加后可在这里编辑或删除")
                                .font(AnimeFont.s(size: 11.5))
                                .foregroundStyle(Color.primary.opacity(0.42))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 18)
                    } else {
                        ForEach(store.subscriptions) { sub in
                            subscriptionCard(sub)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 60)
            }
        }
        .navigationTitle(L("订阅管理"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(L("关闭")) { dismiss() }
                    .font(AnimeFont.s(size: 15, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
            }
        }
        .sheet(isPresented: $showAdd) {
            AddSubscriptionSheet()
                .environmentObject(store)
                .environmentObject(toast)
        }
        .sheet(item: $editingSub) { sub in
            EditSubscriptionSheet(sub: sub)
                .environmentObject(store)
                .environmentObject(toast)
        }
        .alert(item: $confirmDelete) { sub in
            Alert(title: Text("删除订阅？"),
                  message: Text("将删除「\(sub.name)」及其 \(sub.sites.count) 个站点、\(sub.lives.count) 个直播源，无法恢复。"),
                  primaryButton: .destructive(Text(L("删除"))) {
                      store.remove(sub)
                      toast.show("已删除订阅")
                  },
                  secondaryButton: .cancel(Text(L("取消"))))
        }
    }

    private var addCard: some View {
        Button {
            showAdd = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(AnimeFont.s(size: 16, weight: .semibold))
                Text(L("添加订阅"))
                    .font(AnimeFont.s(size: 15, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0).opacity(0.3), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private var subscriptionCountCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(AnimeFont.s(size: 18, weight: .semibold))
                .foregroundStyle(AnimeColor.blue)
            Text(L("订阅数量"))
                .font(AnimeFont.s(size: 15, weight: .semibold))
                .foregroundStyle(Color.primary)
            Spacer(minLength: 0)
            Text("\(store.subscriptions.count)")
                .font(AnimeFont.fixed(size: 20))
                .fontWeight(.bold)
                .foregroundStyle(Color.primary)
        }
        .animeCard(padding: 16, corner: 18)
    }

    private func subscriptionCard(_ sub: TVBoxSubscription) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(sub.name)
                        .font(AnimeFont.s(size: 16, weight: .bold))
                        .foregroundStyle(Color.primary)
                    if !sub.url.isEmpty {
                        Text(sub.url)
                            .font(AnimeFont.s(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.42))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if sub.builtin {
                    AnimeTag(text: L("内置"), color: AnimeColor.blue)
                } else {
                    Menu {
                        Button {
                            editingSub = sub
                        } label: {
                            Label(L("编辑订阅"), systemImage: "pencil")
                        }
                        Button {
                            Task { await refresh(sub) }
                        } label: {
                            Label(L("刷新"), systemImage: "arrow.clockwise")
                        }
                        Button(role: .destructive) {
                            confirmDelete = sub
                        } label: {
                            Label(L("删除订阅"), systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(AnimeFont.s(size: 19))
                            .foregroundStyle(AnimeColor.blue)
                            .frame(width: 34, height: 30)
                    }
                }
            }

            HStack(spacing: 6) {
                AnimeTag(text: "站点 \(sub.sites.count)", color: AnimeColor.blue)
                AnimeTag(text: "直播 \(sub.lives.count)", color: AnimeColor.green)
                AnimeTag(text: "解析 \(sub.parses.count)", color: AnimeColor.purple)
            }

            if let spider = sub.spider, !spider.isEmpty {
                HStack(spacing: 5) {
                    Text("spider")
                        .font(AnimeFont.s(size: 9.5, weight: .bold))
                        .foregroundStyle(AnimeColor.orange)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(AnimeColor.orange.opacity(0.12), in: Capsule())
                    Text(spider)
                        .font(AnimeFont.s(size: 10.5, design: .monospaced))
                        .foregroundStyle(Color.primary.opacity(0.45))
                        .lineLimit(1)
                }
            }

            if sub.sites.isEmpty && sub.lives.isEmpty && sub.parses.isEmpty {
                Text("未解析到 sites / lives / parses 内容")
                    .font(AnimeFont.s(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.45))
            }

            if !sub.sites.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("站点（\(sub.sites.count)）")
                        .font(AnimeFont.s(size: 12, weight: .semibold))
                        .foregroundStyle(AnimeColor.blue)
                    ForEach(sub.sites) { site in
                        siteRow(sub: sub, site: site)
                    }
                }
            }

            if !sub.lives.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("直播源（\(sub.lives.count)）")
                        .font(AnimeFont.s(size: 12, weight: .semibold))
                        .foregroundStyle(AnimeColor.green)
                    ForEach(sub.lives.prefix(6)) { live in
                        HStack(spacing: 6) {
                            Text(live.name.isEmpty ? "未命名" : live.name)
                                .font(AnimeFont.s(size: 12, weight: .medium))
                                .foregroundStyle(Color.primary.opacity(0.8))
                                .lineLimit(1)
                            Text(live.url)
                                .font(AnimeFont.s(size: 10.5))
                                .foregroundStyle(Color.primary.opacity(0.4))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                    if sub.lives.count > 6 {
                        Text("… 共 \(sub.lives.count) 个直播源，可在「直播」页查看")
                            .font(AnimeFont.s(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.4))
                    }
                }
            }

            if !sub.parses.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("解析（\(sub.parses.count)）")
                        .font(AnimeFont.s(size: 12, weight: .semibold))
                        .foregroundStyle(AnimeColor.purple)
                    ForEach(sub.parses.prefix(5)) { p in
                        HStack(spacing: 6) {
                            Text(p.name.isEmpty ? "解析" : p.name)
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.78))
                            Text(p.url)
                                .font(AnimeFont.s(size: 10.5))
                                .foregroundStyle(Color.primary.opacity(0.38))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                    if sub.parses.count > 5 {
                        Text("… 共 \(sub.parses.count) 个解析")
                            .font(AnimeFont.s(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.4))
                    }
                }
            }

            if refreshingID == sub.id {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.8)
                    Text(L("正在加载…"))
                        .font(AnimeFont.s(size: 12))
                        .foregroundStyle(Color.primary.opacity(0.45))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animeCard(padding: 12, corner: 18)
    }

    private func siteRow(sub: TVBoxSubscription, site: TVBoxSite) -> some View {
        let active = store.isActive(sub: sub, site: site)
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(site.name)
                        .font(AnimeFont.s(size: 13, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.9))
                        .lineLimit(1)
                    if !site.isBuiltin {
                        Text(site.kindLabel)
                            .font(AnimeFont.s(size: 9.5, weight: .bold))
                            .foregroundStyle(kindColor(site.kindLabel))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(kindColor(site.kindLabel).opacity(0.12), in: Capsule())
                    }
                }
                Text(site.api.isEmpty ? "本地聚合" : site.api)
                    .font(AnimeFont.s(size: 10.5))
                    .foregroundStyle(Color.primary.opacity(0.42))
                    .lineLimit(1)
                if !site.ext.isEmpty && site.ext != "null" {
                    Text("ext: \(site.extPreview)")
                        .font(AnimeFont.s(size: 10))
                        .foregroundStyle(Color.primary.opacity(0.32))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button {
                store.select(sub: sub, site: site)
                toast.show("已切换首页源：\(site.name)")
            } label: {
                Text(active ? "当前" : "使用")
                    .font(AnimeFont.s(size: 12, weight: .semibold))
                    .foregroundStyle(active ? Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0) : .white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(active ? Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0).opacity(0.14) : Color(red: 47.0 / 255.0, green: 193.0 / 255.0, blue: 33.0 / 255.0), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func kindColor(_ kind: String) -> Color {
        switch kind {
        case "JS": return AnimeColor.orange
        case "PY": return AnimeColor.green
        case "JAR": return AnimeColor.pink
        case "API", "JSON": return AnimeColor.blue
        case "BUILTIN": return AnimeColor.purple
        default: return Color.primary.opacity(0.5)
        }
    }

    private func refresh(_ sub: TVBoxSubscription) async {
        refreshingID = sub.id
        do {
            let updated = try await store.refresh(sub)
            refreshingID = nil
            toast.show("已刷新：\(updated.sites.count) 站点 · \(updated.lives.count) 直播")
        } catch {
            refreshingID = nil
            toast.show(error.localizedDescription)
        }
    }
}

struct AddSubscriptionSheet: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var toast: AnimeToastCenter
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var loading = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("添加 TVBox 订阅")
                            .font(AnimeFont.s(size: 18, weight: .bold))
                            .foregroundStyle(Color.primary)
                        Text("填写订阅 JSON 链接（http/https），或直接粘贴 JSON 文本（需包含 sites / lives / parses 字段）。")
                            .font(AnimeFont.s(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.5))
                            .fixedSize(horizontal: false, vertical: true)

                        TextEditor(text: $text)
                            .font(AnimeFont.s(size: 13))
                            .foregroundStyle(Color.primary)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .frame(height: 150)
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                            }

                        if let errorText {
                            Text(errorText)
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(AnimeColor.pink)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        AnimeMainButton(title: loading ? "解析中…" : L("解析并添加"),
                                        icon: "plus.circle.fill",
                                        enabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !loading) {
                            add()
                        }

                        Text("解析说明：订阅会被解析为站点（JS / PY / JAR / API）、直播源与解析接口列表。苹果CMS JSON 接口源可直接在首页浏览播放；JS / PY / JAR 爬虫源客户端暂不支持执行脚本，仅展示配置。")
                            .font(AnimeFont.s(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.42))
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle(L("添加订阅"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("关闭")) { dismiss() }
                        .font(AnimeFont.s(size: 15, weight: .semibold))
                        .foregroundStyle(AnimeColor.blue)
                }
            }
        }
    }

    private func add() {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        loading = true
        errorText = nil
        Task {
            do {
                let sub = try await store.addSubscription(urlString: raw)
                await MainActor.run {
                    loading = false
                    toast.show("已添加 \(sub.name) · \(sub.sites.count) 站点")
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    loading = false
                    errorText = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - 直播订阅管理（独立入口）

struct LiveSubscriptionView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var toast: AnimeToastCenter
    @Environment(\.dismiss) private var dismiss

    @State private var showAdd = false
    @State private var refreshingID: String?
    @State private var confirmDelete: LiveSubscription?

    private var tvboxLiveCount: Int {
        store.subscriptions.reduce(0) { $0 + $1.lives.count }
    }

    var body: some View {
        ZStack {
            AnimeBackground()
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 12) {
                    infoCard
                    ForEach(store.liveSubscriptions) { sub in
                        liveCard(sub)
                    }
                    if store.liveSubscriptions.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "tv")
                                .font(AnimeFont.s(size: 34, weight: .light))
                                .foregroundStyle(Color.primary.opacity(0.28))
                            Text("还没有添加直播订阅")
                                .font(AnimeFont.s(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.55))
                            Text("支持 m3u / m3u8 / TVBox txt 直播源，例如 https://iptv.tizkornews.top/m3u")
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.42))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 15)
                        }
                        .padding(.top, 20)
                    }
                    addButton
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 60)
            }
        }
        .navigationTitle(L("直播订阅"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(L("关闭")) { dismiss() }
                    .font(AnimeFont.s(size: 15, weight: .semibold))
                    .foregroundStyle(AnimeColor.blue)
            }
        }
        .sheet(isPresented: $showAdd) {
            AddLiveSubscriptionSheet()
                .environmentObject(store)
                .environmentObject(toast)
        }
        .alert(item: $confirmDelete) { sub in
            Alert(title: Text("删除直播订阅？"),
                  message: Text("将删除「\(sub.name)」（\(sub.channelCount) 个频道），无法恢复。"),
                  primaryButton: .destructive(Text(L("删除"))) {
                      store.removeLiveSubscription(sub)
                      toast.show("已删除直播订阅")
                  },
                  secondaryButton: .cancel(Text(L("取消"))))
        }
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "tv.fill")
                    .font(AnimeFont.s(size: 12, weight: .semibold))
                    .foregroundStyle(AnimeColor.green)
                Text("直播源说明")
                    .font(AnimeFont.s(size: 12.5, weight: .semibold))
                    .foregroundStyle(AnimeColor.green)
            }
            Text("可以添加 m3u / m3u8 / TVBox txt 格式的直播源地址，添加后会校验能否解析出频道。另外 TVBox 订阅里的 \(tvboxLiveCount) 个 lives 直播源也会自动出现在「直播」页。")
                .font(AnimeFont.s(size: 11.5))
                .foregroundStyle(Color.primary.opacity(0.55))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animeCard(padding: 12, corner: 16)
    }

    private func liveCard(_ sub: LiveSubscription) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(sub.name)
                        .font(AnimeFont.s(size: 15, weight: .bold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Menu {
                    Button {
                        Task { await refresh(sub) }
                    } label: {
                        Label(L("刷新"), systemImage: "arrow.clockwise")
                    }
                    if sub.id != SubscriptionStore.builtinLiveID {
                        Button(role: .destructive) {
                            confirmDelete = sub
                        } label: {
                            Label(L("删除订阅"), systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(AnimeFont.s(size: 19))
                        .foregroundStyle(AnimeColor.blue)
                        .frame(width: 34, height: 30)
                }
            }
            HStack(spacing: 6) {
                if sub.id == SubscriptionStore.builtinLiveID {
                    AnimeTag(text: "内置直播源", color: AnimeColor.orange)
                }
                AnimeTag(text: "\(sub.channelCount) 频道", color: AnimeColor.green)
                AnimeTag(text: "直播页可用", color: AnimeColor.blue)
                if refreshingID == sub.id {
                    ProgressView().scaleEffect(0.75)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animeCard(padding: 12, corner: 16)
    }

    private var addButton: some View {
        Button {
            showAdd = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(AnimeFont.s(size: 16, weight: .semibold))
                Text(L("添加直播订阅"))
                    .font(AnimeFont.s(size: 15, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(AnimeColor.green, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: AnimeColor.green.opacity(0.3), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private func refresh(_ sub: LiveSubscription) async {
        refreshingID = sub.id
        do {
            let updated = try await store.refreshLiveSubscription(sub)
            refreshingID = nil
            toast.show("已刷新：\(updated.channelCount) 个频道")
        } catch {
            refreshingID = nil
            toast.show(error.localizedDescription)
        }
    }
}

struct AddLiveSubscriptionSheet: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var toast: AnimeToastCenter
    @Environment(\.dismiss) private var dismiss

    @State private var urlText = ""
    @State private var nameText = ""
    @State private var loading = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("添加直播订阅")
                            .font(AnimeFont.s(size: 18, weight: .bold))
                            .foregroundStyle(Color.primary)
                        Text("填写直播源地址（m3u / m3u8 / TVBox txt），添加时会下载并校验能解析出的频道数量。")
                            .font(AnimeFont.s(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.5))
                            .fixedSize(horizontal: false, vertical: true)

                        TextField("https://example.com/live.m3u", text: $urlText)
                            .font(AnimeFont.s(size: 13, design: .monospaced))
                            .foregroundStyle(Color.primary)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(12)
                            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        TextField("名称（可选，默认用域名）", text: $nameText)
                            .font(AnimeFont.s(size: 13))
                            .foregroundStyle(Color.primary)
                            .autocorrectionDisabled()
                            .padding(12)
                            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        if let errorText {
                            Text(errorText)
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(AnimeColor.pink)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        AnimeMainButton(title: loading ? "正在校验…" : L("解析并添加"),
                                        icon: "plus.circle.fill",
                                        color: AnimeColor.green,
                                        enabled: !urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !loading) {
                            add()
                        }

                        Text("支持格式：\n• m3u / m3u8（#EXTINF 列表，读取 group-title 分组与频道名）\n• TVBox 直播 txt（分组,#genre# 与 频道名,地址1#地址2）\n• 如果是网页形式的直播源页面，会尝试自动查找页面里的 m3u/m3u8 链接")
                            .font(AnimeFont.s(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.42))
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle(L("添加直播订阅"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("关闭")) { dismiss() }
                        .font(AnimeFont.s(size: 15, weight: .semibold))
                        .foregroundStyle(AnimeColor.blue)
                }
            }
        }
    }

    private func add() {
        let raw = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        loading = true
        errorText = nil
        Task {
            do {
                let sub = try await store.addLiveSubscription(urlString: raw, name: nameText)
                await MainActor.run {
                    loading = false
                    toast.show("已添加 \(sub.name) · \(sub.channelCount) 个频道")
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    loading = false
                    errorText = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - 编辑自定义订阅（名称 / 地址 / 站点增删改）

private struct EditableSite: Identifiable {
    var key: String
    var name: String
    var api: String
    var ext: String
    var searchable: Bool
    var type: Int?
    var player: String?

    var id: String { key }

    init(site: TVBoxSite) {
        key = site.key
        name = site.name
        api = site.api
        ext = site.ext.isEmpty ? "" : site.ext
        searchable = site.searchable
        type = site.type
        player = site.player
    }

    init(key: String) {
        self.key = key
        name = ""
        api = ""
        ext = ""
        searchable = true
        type = nil
        player = nil
    }

    var model: TVBoxSite {
        TVBoxSite(key: key,
                  name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未命名站点" : name.trimmingCharacters(in: .whitespacesAndNewlines),
                  type: type,
                  api: api.trimmingCharacters(in: .whitespacesAndNewlines),
                  ext: ext.trimmingCharacters(in: .whitespacesAndNewlines),
                  searchable: searchable,
                  player: player)
    }
}

struct EditSubscriptionSheet: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var toast: AnimeToastCenter
    @Environment(\.dismiss) private var dismiss

    let sub: TVBoxSubscription

    @State private var name: String
    @State private var url: String
    @State private var sites: [EditableSite]
    @State private var errorText: String?

    init(sub: TVBoxSubscription) {
        self.sub = sub
        _name = State(initialValue: sub.name)
        _url = State(initialValue: sub.url)
        _sites = State(initialValue: sub.sites.map { EditableSite(site: $0) })
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AnimeBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("订阅信息")
                            .font(AnimeFont.s(size: 14, weight: .bold))
                            .foregroundStyle(Color.primary)

                        fieldCard {
                            TextField("订阅名称", text: $name)
                                .font(AnimeFont.s(size: 14))
                                .foregroundStyle(Color.primary)
                            Divider()
                            TextField("订阅地址（可留空）", text: $url)
                                .font(AnimeFont.s(size: 13, design: .monospaced))
                                .foregroundStyle(Color.primary)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                        }

                        HStack {
                            Text("站点（\(sites.count)）")
                                .font(AnimeFont.s(size: 14, weight: .bold))
                                .foregroundStyle(Color.primary)
                            Spacer()
                            Button {
                                sites.append(EditableSite(key: "site-" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10)))
                            } label: {
                                Label("添加站点", systemImage: "plus.circle.fill")
                                    .font(AnimeFont.s(size: 12.5, weight: .semibold))
                                    .foregroundStyle(AnimeColor.blue)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, 4)

                        if sites.isEmpty {
                            Text("该订阅暂无站点，点右上角「添加站点」手动添加自定义源")
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(Color.primary.opacity(0.45))
                        } else {
                            ForEach($sites) { $site in
                                siteEditor($site)
                            }
                        }

                        if let errorText {
                            Text(errorText)
                                .font(AnimeFont.s(size: 12))
                                .foregroundStyle(AnimeColor.pink)
                        }

                        AnimeMainButton(title: L("保存修改"), icon: "checkmark.circle.fill", enabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                            save()
                        }
                        .padding(.top, 4)
                    }
                    .padding(16)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle(L("编辑订阅"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L("取消")) { dismiss() }
                        .font(AnimeFont.s(size: 14, weight: .semibold))
                        .foregroundStyle(AnimeColor.blue)
                }
            }
        }
    }

    private func fieldCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
    }

    private func siteEditor(_ site: Binding<EditableSite>) -> some View {
        let index = sites.firstIndex(where: { $0.id == site.wrappedValue.id }) ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("站点 \(index + 1)")
                    .font(AnimeFont.s(size: 12, weight: .bold))
                    .foregroundStyle(AnimeColor.blue)
                Spacer()
                Button(role: .destructive) {
                    sites.removeAll { $0.id == site.wrappedValue.id }
                } label: {
                    Label("删除", systemImage: "trash")
                        .font(AnimeFont.s(size: 12, weight: .semibold))
                        .foregroundStyle(AnimeColor.pink)
                }
                .buttonStyle(.plain)
            }
            TextField("站点名称", text: site.name)
                .font(AnimeFont.s(size: 13))
                .foregroundStyle(Color.primary)
                .padding(10)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            TextField("接口地址 / 规则地址（http… 或 builtin://）", text: site.api)
                .font(AnimeFont.s(size: 12, design: .monospaced))
                .foregroundStyle(Color.primary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .padding(10)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            TextField("扩展参数 ext（可留空）", text: site.ext, axis: .vertical)
                .font(AnimeFont.s(size: 12, design: .monospaced))
                .foregroundStyle(Color.primary)
                .lineLimit(2...6)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Toggle(isOn: site.searchable) {
                Text("参与搜索")
                    .font(AnimeFont.s(size: 12.5))
                    .foregroundStyle(Color.primary.opacity(0.8))
            }
            .tint(AnimeColor.blue)
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorText = "订阅名称不能为空"
            return
        }
        var updated = sub
        updated.name = trimmedName
        updated.url = url.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.sites = sites.map { $0.model }
        store.updateSubscription(updated)
        toast.show("已保存订阅：\(updated.name)")
        dismiss()
    }
}
