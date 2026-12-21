import SwiftUI
import UIKit

struct AdminBuiltinPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var items: [BuiltinSource] = []
    @State private var saving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "内置源管理", subtitle: "开关与显示名称", icon: "square.stack.3d.up.fill")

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
                                Spacer(minLength: 0)
                                Toggle("", isOn: $item.enabled)
                                    .labelsHidden()
                                    .tint(AdminTheme.accent)
                            }
                            Text(item.key).font(.system(size: 11)).foregroundStyle(AdminTheme.muted)
                            TextField("显示名称", text: $item.name).adminField()
                        }
                        .padding(13)
                        .background(Color.white.opacity(0.028), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.055), lineWidth: 1))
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
    }

    private func syncFromState() {
        if let list = store.state?.builtin, !list.isEmpty {
            items = list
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
}

struct AdminCustomPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var showEditor = false
    @State private var editingSource: CustomSource?
    @State private var deleteTarget: CustomSource?

    var body: some View {
        let list = store.state?.customSources ?? []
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
                if cs.expired == true { AdminBadge(text: "已过期", style: .danger) }
                Spacer(minLength: 0)
            }
            Text("key：\(cs.key)")
                .font(.system(size: 11))
                .foregroundStyle(AdminTheme.muted)
            Text(cs.api)
                .font(.system(size: 11))
                .foregroundStyle(AdminTheme.muted)
                .lineLimit(2)
            Text(cs.expiryLabel ?? (cs.expiresAt == nil ? "永久有效" : (cs.expiresAt ?? "")))
                .font(.system(size: 11))
                .foregroundStyle(cs.expired == true ? AdminTheme.danger : AdminTheme.muted)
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
        .background(Color.white.opacity(0.028), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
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
    @State private var duration: String
    @State private var renew: String
    @State private var saving = false

    init(source: CustomSource?) {
        self.source = source
        _name = State(initialValue: source?.name ?? "")
        _key = State(initialValue: source?.key ?? "")
        _api = State(initialValue: source?.api ?? "")
        _ext = State(initialValue: source?.ext ?? "")
        _type = State(initialValue: source?.type ?? 1)
        _searchable = State(initialValue: source?.searchable ?? true)
        _enabled = State(initialValue: source?.enabled ?? true)
        _duration = State(initialValue: "month")
        _renew = State(initialValue: "keep")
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

                        field("接口地址 API（苹果CMS JSON / XML 接口，或 drpy JS 引擎地址）",
                              placeholder: "https://example.com/api.php/provide/vod/", text: $api, keyboard: .URL)

                        field("扩展 ext（可选，drpy 规则地址等）", placeholder: "可留空", text: $ext, keyboard: .URL)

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

    private func submit() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else {
            Task { @MainActor in store.errorText = "请填写源名称" }
            return
        }
        saving = true
        let id = source?.id
        let snapshotName = n
        let snapshotKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshotApi = api.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshotExt = ext.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshotType = type
        let snapshotSearchable = searchable
        let snapshotEnabled = enabled
        let snapshotDuration = duration
        let snapshotRenew = renew
        Task {
            let ok = await store.saveSource(id: id, name: snapshotName, key: snapshotKey, api: snapshotApi, ext: snapshotExt,
                                            type: snapshotType, searchable: snapshotSearchable, enabled: snapshotEnabled,
                                            duration: snapshotDuration, renew: snapshotRenew)
            await MainActor.run {
                saving = false
                if ok { dismiss() }
            }
        }
    }
}
