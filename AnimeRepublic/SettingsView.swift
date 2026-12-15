import SwiftUI

struct SettingsView: View {
    @AppStorage("api_base") private var apiBase = "https://bkbfdm.cenmo.fun"
    @AppStorage("mirror_host") private var mirrorHost = "m3bkbfdm.hzhcbkj.cn"
    @State private var clearedTip = false

    var body: some View {
        Form {
            Section {
                TextField("接口地址", text: $apiBase)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField("播放镜像域名", text: $mirrorHost)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Button("恢复默认") {
                    apiBase = "https://bkbfdm.cenmo.fun"
                    mirrorHost = "m3bkbfdm.hzhcbkj.cn"
                }
            } header: {
                Text("接口设置")
            } footer: {
                Text("默认接口地址与播放镜像域名来自 动漫共和国.py。修改接口地址后可自动适配新的同架构域名。")
            }

            Section {
                Button("清除画质探测缓存") {
                    APIClient.shared.clearQualityCache()
                    URLCache.shared.removeAllCachedResponses()
                    clearedTip = true
                }
            } header: {
                Text("缓存")
            }

            Section {
                HStack {
                    Text("版本")
                    Spacer()
                    Text("1.0.0")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("功能来源")
                    Spacer()
                    Text("漫国动漫 · 动漫共和国")
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("说明")
                        .font(.subheadline)
                    Text("首页按频道浏览，支持类型 / 地区 / 年份 / 排序筛选；详情页会按画质拆成独立线路（共和国 · 4K / 1080P 等），播放器内可随时切换画质。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("关于")
            }
        }
        .onChange(of: apiBase) { newValue in
            let t = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            var normalized = t
            while normalized.count > 1 && normalized.hasSuffix("/") {
                normalized.removeLast()
            }
            if normalized != newValue {
                apiBase = normalized
            }
        }
        .onChange(of: mirrorHost) { newValue in
            let t = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if t != newValue {
                mirrorHost = t
            }
        }
        .alert("已清除缓存", isPresented: $clearedTip) {
            Button("好", role: .cancel) {}
        }
    }
}
