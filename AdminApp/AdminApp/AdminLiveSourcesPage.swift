import SwiftUI

struct AdminLiveSourcesPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var sources: [AdminLiveSource] = []
    @State private var editing: AdminLiveSource?
    @State private var adding = false
    @State private var saving = false
    @State private var testResult = ""
    @State private var deleteTarget: AdminLiveSource?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "直播源管理", subtitle: "新增 / 编辑 / 排序 / 启停 / 默认与VIP可见 / 单独授权", icon: "tv.fill")

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("直播源列表").font(.system(size: 15, weight: .bold)).foregroundStyle(AdminTheme.text)
                    Spacer()
                    Text("共 \(sources.count) 个").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                }
                if sources.isEmpty {
                    Text("还没有后台直播源，点击下方按钮新增。")
                        .font(.system(size: 12.5)).foregroundStyle(AdminTheme.muted)
                        .frame(maxWidth: .infinity).padding(18)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(AdminTheme.line, style: StrokeStyle(lineWidth: 1, dash: [4])))
                } else {
                    ForEach(Array(sources.enumerated()), id: \.element.id) { index, src in
                        liveCard(src, index: index)
                    }
                }
                Button {
                    adding = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                        Text("新增直播源")
                    }.frame(maxWidth: .infinity)
                }
                .buttonStyle(AdminPrimaryButtonStyle())
                .disabled(saving)
                if !testResult.isEmpty {
                    Text(testResult).font(.system(size: 11.5)).foregroundStyle(AdminTheme.muted)
                }
                if let err = store.errorText, !err.isEmpty {
                    Text(err).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                }
            }
            .adminCard()
        }
        .onAppear { reload() }
        .onChange(of: store.state?.updatedAt) { _ in reload() }
        .sheet(isPresented: $adding) {
            AdminLiveSourceEditor(source: nil)
                .environmentObject(store)
        }
        .sheet(item: $editing) { src in
            AdminLiveSourceEditor(source: src)
                .environmentObject(store)
        }
        .alert(item: $deleteTarget) { src in
            Alert(title: Text("删除直播源？"),
                  message: Text("删除后将同步从用户端移除，并可能影响用户收藏、观看记录和单独授权记录，无法恢复。"),
                  primaryButton: .destructive(Text("删除")) {
                      sources.removeAll { $0.id == src.id }
                      resave()
                  },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    private func reload() {
        sources = store.loadLiveSources().sorted { $0.sort < $1.sort }
    }

    private func resave() {
        saving = true
        let snapshot = sources
        Task {
            let ok = await store.saveLiveSources(snapshot)
            await MainActor.run {
                saving = false
                if ok { store.showToast("直播源已保存") }
            }
        }
    }

    private func liveCard(_ src: AdminLiveSource, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(src.name).font(.system(size: 14, weight: .bold)).foregroundStyle(AdminTheme.text)
                AdminBadge(text: src.enabled ? "启用" : "禁用", style: src.enabled ? .normal : .off)
                if src.visibleDefault { AdminBadge(text: "普通可见", style: .off) }
                if src.visibleVIP { AdminBadge(text: "VIP可见", style: .warn) }
                Spacer(minLength: 0)
            }
            Text(src.url).font(.system(size: 11, design: .monospaced)).foregroundStyle(AdminTheme.muted).lineLimit(2)
            Text("分类：\(src.group.isEmpty ? "默认" : src.group) · 排序：\(src.sort)")
                .font(.system(size: 11.5)).foregroundStyle(AdminTheme.muted)
            if !src.note.isEmpty {
                Text(src.note).font(.system(size: 11.5)).foregroundStyle(AdminTheme.muted)
            }
            Text("创建：\(src.createdAt) · 更新：\(src.updatedAt)")
                .font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted.opacity(0.85)).lineLimit(1)

            HStack(spacing: 8) {
                Button {
                    editing = src
                } label: { Text("编辑") }
                .buttonStyle(AdminSmallButtonStyle())
                Button {
                    Task { await test(src) }
                } label: { Text("测试") }
                .buttonStyle(AdminSmallButtonStyle())
                Button {
                    if index > 0 { sources.swapAt(index, index - 1); normalizeSort(); resave() }
                } label: { Text("上移") }
                .buttonStyle(AdminSmallButtonStyle())
                Button {
                    if index < sources.count - 1 { sources.swapAt(index, index + 1); normalizeSort(); resave() }
                } label: { Text("下移") }
                .buttonStyle(AdminSmallButtonStyle())
                Spacer(minLength: 0)
                Button {
                    sources[index].enabled.toggle()
                    sources[index].updatedAt = nowString()
                    resave()
                } label: { Text(src.enabled ? "禁用" : "启用") }
                .buttonStyle(AdminSmallButtonStyle())
                Button {
                    deleteTarget = src
                } label: { Text("删除") }
                .buttonStyle(AdminSmallButtonStyle(color: AdminTheme.danger.opacity(0.85), textColor: .white))
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func normalizeSort() {
        for i in sources.indices { sources[i].sort = i + 1 }
    }

    private func nowString() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: Date())
    }

    private func test(_ src: AdminLiveSource) async {
        guard let url = URL(string: src.url) else {
            await MainActor.run { testResult = "地址无效" }
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 12
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, (200..<500).contains(http.statusCode) {
                await MainActor.run { testResult = "「\(src.name)」可访问：HTTP \(http.statusCode)" }
            } else {
                await MainActor.run { testResult = "「\(src.name)」不可访问" }
            }
        } catch {
            await MainActor.run { testResult = "「\(src.name)」不可访问：\(error.localizedDescription)" }
        }
    }
}

struct AdminLiveSourceEditor: View {
    @EnvironmentObject private var store: AdminStore
    @Environment(\.dismiss) private var dismiss
    let source: AdminLiveSource?

    @State private var name: String
    @State private var group: String
    @State private var url: String
    @State private var logo: String
    @State private var sort: Int
    @State private var enabled: Bool
    @State private var visibleDefault: Bool
    @State private var visibleVIP: Bool
    @State private var note: String
    @State private var saving = false
    @State private var errorText = ""

    init(source: AdminLiveSource?) {
        self.source = source
        _name = State(initialValue: source?.name ?? "")
        _group = State(initialValue: source?.group ?? "直播")
        _url = State(initialValue: source?.url ?? "")
        _logo = State(initialValue: source?.logo ?? "")
        _sort = State(initialValue: source?.sort ?? 0)
        _enabled = State(initialValue: source?.enabled ?? true)
        _visibleDefault = State(initialValue: source?.visibleDefault ?? false)
        _visibleVIP = State(initialValue: source?.visibleVIP ?? true)
        _note = State(initialValue: source?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AdminTheme.background
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("名称").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("例如：央视直播", text: $name).adminField()
                        Text("分类").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("例如：央视 / 卫视 / 电影", text: $group).adminField()
                        Text("播放地址").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("https://example.com/live.m3u", text: $url).adminField()
                        Text("封面地址").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("可选", text: $logo).adminField()
                        Text("排序").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("1", value: $sort, format: .number).keyboardType(.numberPad).adminField()
                        Text("备注").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("可选", text: $note).adminField()
                        Toggle("启用", isOn: $enabled).tint(AdminTheme.accent)
                        Toggle("默认普通用户可见", isOn: $visibleDefault).tint(AdminTheme.accent)
                        Toggle("VIP 用户可见", isOn: $visibleVIP).tint(AdminTheme.accent)
                        if !errorText.isEmpty {
                            Text(errorText).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                        }
                        Button {
                            save()
                        } label: {
                            HStack {
                                if saving { ProgressView().tint(.white) }
                                Text("保存直播源")
                            }.frame(maxWidth: .infinity)
                        }
                        .buttonStyle(AdminPrimaryButtonStyle())
                        .disabled(saving)
                    }
                    .padding(16)
                }
            }
            .navigationTitle(source == nil ? "新增直播源" : "编辑直播源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.foregroundStyle(AdminTheme.accent2)
                }
            }
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, u.lowercased().hasPrefix("http") else {
            errorText = "请填写名称和有效的 http/https 播放地址"
            return
        }
        var all = store.loadLiveSources()
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        let now = f.string(from: Date())
        if let index = all.firstIndex(where: { $0.id == source?.id }) {
            all[index].name = n
            all[index].group = group.trimmingCharacters(in: .whitespacesAndNewlines)
            all[index].url = u
            all[index].logo = logo.trimmingCharacters(in: .whitespacesAndNewlines)
            all[index].sort = sort
            all[index].enabled = enabled
            all[index].visibleDefault = visibleDefault
            all[index].visibleVIP = visibleVIP
            all[index].note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            all[index].updatedAt = now
        } else {
            let maxSort = all.map { $0.sort }.max() ?? 0
            all.append(AdminLiveSource(id: "live_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased(),
                                       name: n, group: group.trimmingCharacters(in: .whitespacesAndNewlines),
                                       url: u, logo: logo.trimmingCharacters(in: .whitespacesAndNewlines),
                                       sort: sort > 0 ? sort : maxSort + 1, enabled: enabled,
                                       visibleDefault: visibleDefault, visibleVIP: visibleVIP,
                                       note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                                       createdAt: now, updatedAt: now))
        }
        saving = true
        Task {
            let ok = await store.saveLiveSources(all)
            await MainActor.run {
                saving = false
                if ok { dismiss() } else { errorText = store.errorText ?? "保存失败" }
            }
        }
    }
}
