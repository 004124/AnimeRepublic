import SwiftUI
import UIKit

struct AdminBuiltinPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var items: [BuiltinSource] = []
    @State private var saving = false
    @State private var editingSource: BuiltinSource?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "内置源管理", subtitle: "开关、显示名称与播放器", icon: "square.stack.3d.up.fill")

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("内置源列表").font(.system(size: 15, weight: .bold)).foregroundStyle(AdminTheme.text)
                    Spacer()
                    Text("启用 \(items.filter { $0.enabled }.count) / \(items.count)")
                        .font(.system(size: 12))
                        .foregroundStyle(AdminTheme.muted)
                }

                if items.isEmpty {
                    Text("暂无可管理的内置源").font(.system(size: 12.5)).foregroundStyle(AdminTheme.muted)
                        .frame(maxWidth: .infinity).padding(18)
                } else {
                    ForEach($items) { $item in
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(spacing: 6) {
                                Text(item.name).font(.system(size: 14, weight: .bold)).foregroundStyle(AdminTheme.text)
                                AdminBadge(text: item.enabled ? "启用" : "已关闭", style: item.enabled ? .normal : .off)
                                if item.mode == "drpy" {
                                    AdminBadge(text: "自定义 JS 规则", style: .warn)
                                } else if item.mode == "cms" {
                                    AdminBadge(text: "自定义 API", style: .warn)
                                } else {
                                    AdminBadge(text: "默认内置", style: .off)
                                }
                                Spacer(minLength: 0)
                                Toggle("", isOn: $item.enabled)
                                    .labelsHidden()
                                    .tint(AdminTheme.accent)
                            }
                            HStack(spacing: 6) {
                                Text(item.key).font(.system(size: 11)).foregroundStyle(AdminTheme.muted)
                                Spacer(minLength: 0)
                                moveControls(for: item)
                            }
                            TextField("显示名称", text: $item.name).adminField()
                            HStack(spacing: 10) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(AdminTheme.accent2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("音乐播放器播放").font(.system(size: 13, weight: .semibold)).foregroundStyle(AdminTheme.text)
                                    Text(item.playerMode == "music" ? "已开启：使用音乐播放器" : "已关闭：使用默认视频播放器")
                                        .font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted)
                                }
                                Spacer(minLength: 0)
                                Toggle("", isOn: musicPlayerSelection($item))
                                    .labelsHidden()
                                    .tint(AdminTheme.accent)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 38)
                            .background(AdminTheme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                            Button {
                                editingSource = item
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                                    Text("编辑源代码")
                                }
                            }
                            .buttonStyle(AdminSmallButtonStyle())
                        }
                        .padding(13)
                        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    }
                }

                Button {
                    save()
                } label: {
                    HStack {
                        if saving { ProgressView().tint(.white) }
                        Text("保存内置源设置")
                    }
                }
                .buttonStyle(AdminPrimaryButtonStyle())
                .disabled(saving || items.isEmpty)

                if let err = store.errorText, !err.isEmpty {
                    Text(err).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                }
            }
            .adminCard()
        }
        .onAppear { syncFromState() }
        .onChange(of: store.state?.updatedAt) { _ in syncFromState() }
        .sheet(item: $editingSource) { source in
            AdminBuiltinEditor(source: source)
                .environmentObject(store)
        }
    }

    private func syncFromState() {
        let list = store.orderedBuiltinSources
        if !list.isEmpty {
            items = list
        }
    }

    @ViewBuilder
    private func moveControls(for item: BuiltinSource) -> some View {
        let order = store.visibleSourceOrder
        let idx = order.firstIndex(of: item.key)
        HStack(spacing: 5) {
            if let idx {
                Text("顺序 \(idx + 1)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(AdminTheme.muted)
            }
            Button {
                moveSource(item.key, -1)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 26, height: 24)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .foregroundStyle(AdminTheme.text)
            .disabled(idx == nil || (idx ?? 0) <= 0)
            .opacity(idx == nil || (idx ?? 0) <= 0 ? 0.35 : 1)

            Button {
                moveSource(item.key, 1)
            } label: {
                Image(systemName: "arrow.down")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 26, height: 24)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .foregroundStyle(AdminTheme.text)
            .disabled(idx == nil || (idx ?? 0) >= order.count - 1)
            .opacity(idx == nil || (idx ?? 0) >= order.count - 1 ? 0.35 : 1)
        }
    }

    private func moveSource(_ key: String, _ offset: Int) {
        let snapshot = items
        Task {
            _ = await store.saveBuiltin(snapshot)
            _ = await store.moveSource(key: key, by: offset)
        }
    }

    private func save() {
        saving = true
        let snapshot = items
        Task {
            _ = await store.saveBuiltin(snapshot)
            await MainActor.run { saving = false }
        }
    }

    private func musicPlayerSelection(_ item: Binding<BuiltinSource>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue.playerMode == "music" }, set: { newValue in
            item.wrappedValue.player = newValue ? "music" : "video"
            save()
        })
    }
}

struct AdminCustomPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var showEditor = false
    @State private var editingSource: CustomSource?
    @State private var deleteTarget: CustomSource?

    var body: some View {
        let list = store.orderedCustomSources
        let enabledCount = list.filter { $0.enabled && !($0.expired ?? false) }.count
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "自定义源管理", subtitle: "新增 / 编辑 / 删除 / 有效期", icon: "link")

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("自定义源列表").font(.system(size: 15, weight: .bold)).foregroundStyle(AdminTheme.text)
                    Spacer()
                    Text("启用 \(enabledCount) / \(list.count)")
                        .font(.system(size: 12))
                        .foregroundStyle(AdminTheme.muted)
                }

                if list.isEmpty {
                    Text("还没有自定义源，点击下方按钮添加。")
                        .font(.system(size: 12.5))
                        .foregroundStyle(AdminTheme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(AdminTheme.line, style: StrokeStyle(lineWidth: 1, dash: [4])))
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(list) { cs in
                            sourceCard(cs)
                        }
                    }
                }

                Button {
                    editingSource = nil
                    showEditor = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                        Text("新增自定义源")
                    }
                }
                .buttonStyle(AdminPrimaryButtonStyle())

                if let err = store.errorText, !err.isEmpty {
                    Text(err).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                }
            }
            .adminCard()
        }
        .sheet(isPresented: $showEditor) {
            AdminCustomSourceEditor(source: editingSource)
                .environmentObject(store)
        }
        .alert(item: $deleteTarget) { cs in
            Alert(title: Text("删除自定义源？"),
                  message: Text("确定删除「\(cs.name)」吗？删除后使用该源的设备将无法继续使用。"),
                  primaryButton: .destructive(Text("删除")) {
                      Task { _ = await store.deleteSource(id: cs.id) }
                  },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    private func sourceCard(_ cs: CustomSource) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 5) {
                Text(cs.name).font(.system(size: 14, weight: .bold)).foregroundStyle(AdminTheme.text).lineLimit(1)
                AdminBadge(text: cs.enabled ? "启用" : "停用", style: cs.enabled ? .normal : .off)
                AdminBadge(text: sourceTypeLabel(cs.type), style: cs.type == 2 ? .warn : .off)
                AdminBadge(text: playerLabel(cs.playerMode), style: cs.playerMode == "music" ? .warn : .off)
                if cs.expired == true { AdminBadge(text: "已过期", style: .danger) }
                Spacer(minLength: 0)
            }
            Text("key：\(cs.key)")
                .font(.system(size: 11))
                .foregroundStyle(AdminTheme.muted)
            HStack(spacing: 6) {
                if let pos = store.sourcePosition(cs.key) {
                    Text("显示顺序 \(pos)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(AdminTheme.muted)
                }
                Spacer(minLength: 0)
                customMoveButtons(for: cs)
            }
            if isInlineCode(cs) {
                Text("JS 规则代码 · \(cs.ext.trimmingCharacters(in: .whitespacesAndNewlines).count) 字符")
                    .font(.system(size: 11))
                    .foregroundStyle(AdminTheme.warn)
                Text(codePreview(cs.ext))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(AdminTheme.muted)
                    .lineLimit(2)
            } else {
                Text(cs.api)
                    .font(.system(size: 11))
                    .foregroundStyle(AdminTheme.muted)
                    .lineLimit(2)
                if cs.type == 2, !cs.ext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("规则：\(cs.ext)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(AdminTheme.muted)
                        .lineLimit(2)
                }
            }
            Text(cs.expiryLabel ?? (cs.expiresAt == nil ? "永久有效" : (cs.expiresAt ?? "")))
                .font(.system(size: 11))
                .foregroundStyle(cs.expired == true ? AdminTheme.danger : AdminTheme.muted)
            HStack(spacing: 10) {
                Image(systemName: "music.note")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AdminTheme.accent2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("音乐播放器播放").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AdminTheme.text)
                    Text(cs.playerMode == "music" ? "已开启：使用音乐播放器" : "已关闭：使用默认视频播放器")
                        .font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted)
                }
                Spacer(minLength: 0)
                Toggle("", isOn: Binding(get: { cs.playerMode == "music" }, set: { setMusicPlayer(for: cs, enabled: $0) }))
                    .labelsHidden()
                    .tint(AdminTheme.accent)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack(spacing: 8) {
                Button {
                    editingSource = cs
                    showEditor = true
                } label: {
                    Text("编辑")
                }
                .buttonStyle(AdminSmallButtonStyle())

                Button {
                    deleteTarget = cs
                } label: {
                    Text("删除")
                }
                .buttonStyle(AdminSmallButtonStyle(color: AdminTheme.danger, textColor: .white))
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    @ViewBuilder
    private func customMoveButtons(for cs: CustomSource) -> some View {
        let order = store.visibleSourceOrder
        let idx = order.firstIndex(of: cs.key)
        HStack(spacing: 5) {
            Button {
                Task { _ = await store.moveSource(key: cs.key, by: -1) }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up")
                    Text("上移")
                }
                .font(.system(size: 10.5, weight: .semibold))
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .foregroundStyle(AdminTheme.text)
            .disabled(idx == nil || (idx ?? 0) <= 0)
            .opacity(idx == nil || (idx ?? 0) <= 0 ? 0.35 : 1)

            Button {
                Task { _ = await store.moveSource(key: cs.key, by: 1) }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.down")
                    Text("下移")
                }
                .font(.system(size: 10.5, weight: .semibold))
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .foregroundStyle(AdminTheme.text)
            .disabled(idx == nil || (idx ?? 0) >= order.count - 1)
            .opacity(idx == nil || (idx ?? 0) >= order.count - 1 ? 0.35 : 1)
        }
    }

    private func sourceTypeLabel(_ type: Int) -> String {
        switch type {
        case 2: return "drpy JS"
        case 0: return "CMS XML"
        default: return "CMS JSON"
        }
    }

    private func playerLabel(_ mode: String) -> String {
        switch mode {
        case "music": return "音乐播放器"
        case "video": return "视频播放器"
        default: return "自动播放器"
        }
    }

    private func setMusicPlayer(for cs: CustomSource, enabled: Bool) {
        Task {
            _ = await store.saveSource(id: cs.id, name: cs.name, key: cs.key, api: cs.api, ext: cs.ext,
                                       type: cs.type, searchable: cs.searchable, enabled: cs.enabled,
                                       duration: "forever", renew: "keep", player: enabled ? "music" : "video")
        }
    }

    private func isInlineCode(_ cs: CustomSource) -> Bool {
        let value = cs.ext.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cs.type == 2, !value.isEmpty else { return false }
        return !(value.lowercased().hasPrefix("http") && !value.contains("\n"))
    }

    private func codePreview(_ code: String) -> String {
        let lines = code.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespaces) }
        let picked = lines.first(where: { $0.contains("title") || $0.contains("host") || $0.contains("var rule") || $0.contains("rule =") })
        return picked.map { String($0.prefix(88)) } ?? String(code.prefix(88))
    }
}

struct AdminCustomSourceEditor: View {
    @EnvironmentObject private var store: AdminStore
    @Environment(\.dismiss) private var dismiss
    let source: CustomSource?

    @State private var name: String
    @State private var key: String
    @State private var api: String
    @State private var ext: String
    @State private var type: Int
    @State private var searchable: Bool
    @State private var enabled: Bool
    @State private var playerMusic: Bool
    @State private var duration: String
    @State private var renew: String
    @State private var ruleMode: String
    @State private var saving = false

    init(source: CustomSource?) {
        self.source = source
        let initialExt = source?.ext ?? ""
        let trimmedExt = initialExt.trimmingCharacters(in: .whitespacesAndNewlines)
        let looksLikeURL = trimmedExt.lowercased().hasPrefix("http") && !trimmedExt.contains("\n")
        _name = State(initialValue: source?.name ?? "")
        _key = State(initialValue: source?.key ?? "")
        _api = State(initialValue: source?.api ?? "")
        _ext = State(initialValue: initialExt)
        _type = State(initialValue: source?.type ?? 2)
        _searchable = State(initialValue: source?.searchable ?? true)
        _enabled = State(initialValue: source?.enabled ?? true)
        _playerMusic = State(initialValue: source?.playerMode == "music")
        _duration = State(initialValue: "month")
        _renew = State(initialValue: "keep")
        _ruleMode = State(initialValue: trimmedExt.isEmpty ? "code" : (looksLikeURL ? "link" : "code"))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AdminTheme.background
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        field("名称", placeholder: "例如：我的影视", text: $name)

                        VStack(alignment: .leading, spacing: 5) {
                            fieldLabel("唯一标识 key（字母/数字/下划线/短横线）")
                            TextField("例如：mysite", text: $key)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .adminField()
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            fieldLabel("接口类型")
                            Picker("接口类型", selection: $type) {
                                Text("1 · 苹果CMS JSON").tag(1)
                                Text("0 · 苹果CMS XML").tag(0)
                                Text("2 · drpy JS 规则").tag(2)
                            }
                            .pickerStyle(.menu)
                            .tint(AdminTheme.accent2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .frame(height: 44)
                            .background(AdminTheme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.13), lineWidth: 1))
                        }

                        if type == 2 {
                            VStack(alignment: .leading, spacing: 5) {
                                fieldLabel("drpy 规则来源")
                                Picker("drpy 规则来源", selection: $ruleMode) {
                                    Text("完整 JS 规则代码").tag("code")
                                    Text("规则链接").tag("link")
                                }
                                .pickerStyle(.segmented)
                            }

                            if ruleMode == "code" {
                                VStack(alignment: .leading, spacing: 5) {
                                    fieldLabel("JS 规则代码（完整粘贴，支持 var rule = { ... } 规则）")
                                    codeEditor
                                    Text("API 会自动使用内置 drpy 引擎地址，保存后 App 拉取远程配置即可直接执行这段规则。")
                                        .font(.system(size: 11))
                                        .foregroundStyle(AdminTheme.muted)
                                        .lineSpacing(3)
                                }
                            } else {
                                field("接口地址 API（drpy JS 引擎地址，可留空自动填充）",
                                      placeholder: "可留空，默认 https://drpy.local/rule.js", text: $api, keyboard: .URL)
                                field("规则链接 ext（.js 规则地址）", placeholder: "https://example.com/rule.js", text: $ext, keyboard: .URL)
                            }
                        } else {
                            field("接口地址 API（苹果CMS JSON / XML 接口）",
                                  placeholder: "https://example.com/api.php/provide/vod/", text: $api, keyboard: .URL)
                            field("扩展 ext（可选）", placeholder: "可留空", text: $ext, keyboard: .URL)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            fieldLabel("播放器")
                            Toggle(isOn: $playerMusic) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("音乐播放器播放").font(.system(size: 14, weight: .semibold)).foregroundStyle(AdminTheme.text)
                                    Text(playerMusic ? "已开启：使用音乐播放器" : "已关闭：使用默认视频播放器")
                                        .font(.system(size: 11)).foregroundStyle(AdminTheme.muted)
                                }
                            }
                            .tint(AdminTheme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Text("音乐类源请开启；普通影视源保持关闭即使用默认视频播放器。")
                                .font(.system(size: 11))
                                .foregroundStyle(AdminTheme.muted)
                        }

                        if source == nil {
                            VStack(alignment: .leading, spacing: 5) {
                                fieldLabel("生效时间 / 有效期")
                                Picker("有效期", selection: $duration) {
                                    Text("1 个月").tag("month")
                                    Text("1 个季度（3 个月）").tag("quarter")
                                    Text("1 年").tag("year")
                                    Text("永久有效").tag("forever")
                                }
                                .pickerStyle(.menu)
                                .tint(AdminTheme.accent2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .frame(height: 44)
                                .background(AdminTheme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.13), lineWidth: 1))
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 5) {
                                fieldLabel("续期 / 有效期（保持 = 不改）")
                                if let label = source?.expiryLabel {
                                    Text("当前：\(label)").font(.system(size: 11)).foregroundStyle(AdminTheme.muted)
                                }
                                Picker("续期", selection: $renew) {
                                    Text("保持当前").tag("keep")
                                    Text("重新计算：1 个月").tag("month")
                                    Text("重新计算：1 个季度").tag("quarter")
                                    Text("重新计算：1 年").tag("year")
                                    Text("永久有效").tag("forever")
                                }
                                .pickerStyle(.menu)
                                .tint(AdminTheme.accent2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .frame(height: 44)
                                .background(AdminTheme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.13), lineWidth: 1))
                            }
                        }

                        VStack(spacing: 2) {
                            Toggle("可搜索", isOn: $searchable).tint(AdminTheme.accent)
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(AdminTheme.text)
                                .padding(.vertical, 8)
                            Divider().background(AdminTheme.line)
                            Toggle("启用", isOn: $enabled).tint(AdminTheme.accent)
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(AdminTheme.text)
                                .padding(.vertical, 8)
                        }
                        .padding(.horizontal, 12)
                        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        if let err = store.errorText, !err.isEmpty {
                            Text(err).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                        }

                        Button {
                            submit()
                        } label: {
                            HStack {
                                if saving { ProgressView().tint(.white) }
                                Text(source == nil ? "添加源" : "保存修改")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(AdminPrimaryButtonStyle())
                        .disabled(saving)
                    }
                    .padding(16)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle(source == nil ? "新增自定义源" : "编辑自定义源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(AdminTheme.accent2)
                }
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
    }

    private func field(_ label: String, placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel(label)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .adminField()
        }
    }

    private var codeEditor: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Circle().fill(Color(red: 1, green: 95 / 255, blue: 87 / 255)).frame(width: 9, height: 9)
                Circle().fill(Color(red: 254 / 255, green: 188 / 255, blue: 46 / 255)).frame(width: 9, height: 9)
                Circle().fill(Color(red: 40 / 255, green: 200 / 255, blue: 64 / 255)).frame(width: 9, height: 9)
                Text((key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "rule" : key.trimmingCharacters(in: .whitespacesAndNewlines)) + ".rule.js")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(AdminTheme.muted)
                Spacer()
                Text("\(ext.count) 字符")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(AdminTheme.muted)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Color.white.opacity(0.08))
            TextEditor(text: $ext)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(Color(red: 232 / 255, green: 236 / 255, blue: 245 / 255))
                .scrollContentBackground(.hidden)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(8)
                .frame(minHeight: 340)
                .background(Color(red: 17 / 255, green: 18 / 255, blue: 22 / 255))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func submit() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else {
            Task { @MainActor in store.errorText = "请填写源名称" }
            return
        }
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else {
            Task { @MainActor in store.errorText = "请填写唯一标识 key" }
            return
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        guard k.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            Task { @MainActor in store.errorText = "key 只能包含字母、数字、下划线和短横线" }
            return
        }
        var snapshotApi = api.trimmingCharacters(in: .whitespacesAndNewlines)
        var snapshotExt = ext.trimmingCharacters(in: .whitespacesAndNewlines)
        if type == 2 {
            if ruleMode == "code" {
                guard !snapshotExt.isEmpty else {
                    Task { @MainActor in store.errorText = "请粘贴完整的 JS 规则代码" }
                    return
                }
                if snapshotApi.isEmpty { snapshotApi = "https://drpy.local/rule.js" }
            } else {
                if snapshotExt.isEmpty && !snapshotApi.isEmpty {
                    snapshotExt = snapshotApi
                    snapshotApi = "https://drpy.local/rule.js"
                }
                guard !snapshotExt.isEmpty else {
                    Task { @MainActor in store.errorText = "请填写规则链接 ext" }
                    return
                }
                if snapshotApi.isEmpty { snapshotApi = "https://drpy.local/rule.js" }
            }
        } else {
            guard !snapshotApi.isEmpty else {
                Task { @MainActor in store.errorText = "请填写接口地址 API" }
                return
            }
        }
        saving = true
        let id = source?.id
        let snapshotName = n
        let snapshotKey = k
        let snapshotType = type
        let snapshotSearchable = searchable
        let snapshotEnabled = enabled
        let snapshotPlayer = playerMusic ? "music" : "video"
        let snapshotDuration = duration
        let snapshotRenew = renew
        Task {
            let ok = await store.saveSource(id: id, name: snapshotName, key: snapshotKey, api: snapshotApi, ext: snapshotExt,
                                            type: snapshotType, searchable: snapshotSearchable, enabled: snapshotEnabled,
                                            duration: snapshotDuration, renew: snapshotRenew, player: snapshotPlayer)
            await MainActor.run {
                saving = false
                if ok { dismiss() }
            }
        }
    }
}


struct AdminBuiltinEditor: View {
    @EnvironmentObject private var store: AdminStore
    @Environment(\.dismiss) private var dismiss
    let source: BuiltinSource

    @State private var mode: String
    @State private var name: String
    @State private var api: String
    @State private var ext: String
    @State private var type: Int
    @State private var searchable: Bool
    @State private var saving = false
    @State private var localError = ""

    init(source: BuiltinSource) {
        self.source = source
        _mode = State(initialValue: source.mode)
        _name = State(initialValue: source.overrideName ?? "")
        _api = State(initialValue: source.overrideApi ?? "")
        let ovExt = source.overrideExt ?? ""
        let hasOverride = source.mode != "default"
        _ext = State(initialValue: hasOverride ? ovExt : (source.defaultCode ?? ""))
        _type = State(initialValue: source.overrideType ?? 1)
        _searchable = State(initialValue: source.overrideSearchable ?? true)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AdminTheme.background
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            Text(source.key).font(.system(size: 12, design: .monospaced)).foregroundStyle(AdminTheme.muted)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = ext
                                store.showToast("已复制规则源码")
                            } label: {
                                Text("复制源码")
                            }
                            .buttonStyle(AdminSmallButtonStyle())
                            Button {
                                resetToDefault()
                            } label: {
                                Text("恢复默认内置")
                            }
                            .buttonStyle(AdminSmallButtonStyle())
                            if source.hasOverridePrev == true {
                                Button {
                                    restorePrev()
                                } label: {
                                    Text("恢复上一版本")
                                }
                                .buttonStyle(AdminSmallButtonStyle())
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("源模式").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            Picker("源模式", selection: $mode) {
                                Text("默认内置（不覆盖）").tag("default")
                                Text("CMS API 源").tag("cms")
                                Text("drpy JS 规则代码").tag("drpy")
                            }
                            .pickerStyle(.segmented)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("显示名称（可选）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            TextField("留空使用默认名称", text: $name).adminField()
                        }

                        if mode == "cms" {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("API 接口地址").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                                TextField("https://example.com/api.php/provide/vod/", text: $api)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .adminField()
                                Picker("CMS 接口类型", selection: $type) {
                                    Text("1 · 苹果CMS JSON").tag(1)
                                    Text("0 · 苹果CMS XML").tag(0)
                                }
                                .pickerStyle(.segmented)
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text(mode == "default" ? "内置默认 JS 规则代码（完整内容，只读参考，切换到 drpy 模式可编辑）" : (mode == "drpy" ? "JS 规则代码 / 规则地址" : "扩展 ext（可选）"))
                                .font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                                VStack(spacing: 0) {
                                    HStack(spacing: 6) {
                                        Circle().fill(Color(red: 1, green: 95 / 255, blue: 87 / 255)).frame(width: 9, height: 9)
                                        Circle().fill(Color(red: 254 / 255, green: 188 / 255, blue: 46 / 255)).frame(width: 9, height: 9)
                                        Circle().fill(Color(red: 40 / 255, green: 200 / 255, blue: 64 / 255)).frame(width: 9, height: 9)
                                        Text(mode == "drpy" ? source.key + ".rule.js" : source.key + ".api.json")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(AdminTheme.muted)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 10)
                                    .frame(height: 28)
                                    .background(Color.white.opacity(0.08))
                                    TextEditor(text: $ext)
                                        .font(.system(size: 12.5, design: .monospaced))
                                        .foregroundStyle(Color(red: 232 / 255, green: 236 / 255, blue: 245 / 255))
                                        .scrollContentBackground(.hidden)
                                        .padding(8)
                                        .frame(minHeight: 320)
                                        .background(Color(red: 17 / 255, green: 18 / 255, blue: 22 / 255))
                                        .disabled(mode == "default")
                                        .opacity(mode == "default" ? 0.88 : 1)
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                        }

                        if mode != "default" {
                            Toggle("可搜索", isOn: $searchable)
                                .tint(AdminTheme.accent)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(AdminTheme.text)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        let errText = !localError.isEmpty ? localError : (store.errorText ?? "")
                        if !errText.isEmpty {
                            Text(errText).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                        }

                        Button {
                            save()
                        } label: {
                            HStack {
                                if saving { ProgressView().tint(.white) }
                                Text("保存并生效")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(AdminPrimaryButtonStyle())
                        .disabled(saving)

                        Text("保存后 App 启动或回到前台自动拉取新的源代码并替换该内置源；如果新代码出错，可点「恢复默认内置」或「恢复上一版本」一键还原。")
                            .font(.system(size: 11))
                            .foregroundStyle(AdminTheme.muted)
                            .lineSpacing(3)
                    }
                    .padding(16)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("编辑源代码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(AdminTheme.accent2)
                }
            }
        }
    }

    private func save() {
        localError = ""
        if mode == "cms" && !(api.hasPrefix("http://") || api.hasPrefix("https://")) {
            localError = "CMS 模式的接口地址必须以 http:// 或 https:// 开头"
            return
        }
        saving = true
        Task {
            let ok = await store.saveBuiltinOverride(key: source.key, doAction: "save", mode: mode,
                                                      name: name, api: api, ext: ext, type: type, searchable: searchable)
            await MainActor.run {
                saving = false
                if ok { dismiss() }
            }
        }
    }

    private func resetToDefault() {
        Task {
            let ok = await store.saveBuiltinOverride(key: source.key, doAction: "reset", mode: "default",
                                                      name: "", api: "", ext: "", type: 1, searchable: true)
            await MainActor.run { if ok { dismiss() } }
        }
    }

    private func restorePrev() {
        Task {
            let ok = await store.saveBuiltinOverride(key: source.key, doAction: "restore", mode: mode,
                                                      name: name, api: api, ext: ext, type: type, searchable: searchable)
            await MainActor.run { if ok { dismiss() } }
        }
    }
}
