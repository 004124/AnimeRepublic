import SwiftUI

struct SearchView: View {
    @State private var key = ""
    @State private var items: [VideoItem] = []
    @State private var page = 1
    @State private var loading = false
    @State private var searched = false
    @State private var errorMsg: String?
    @State private var history: [String] = UserDefaults.standard.stringArray(forKey: "search_history") ?? []

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                searchBar
                if !history.isEmpty && !searched {
                    historySection
                }
                if loading {
                    ProgressView("搜索中…").padding(.top, 40)
                } else if let err = errorMsg {
                    Text(err)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 40)
                } else if searched && items.isEmpty {
                    Text("没有找到相关动漫")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 40)
                } else if !items.isEmpty {
                    VideoGrid(items: items)
                    if items.count >= 20 {
                        Button("加载更多") {
                            Task { await loadMore() }
                        }
                        .buttonStyle(.bordered)
                        .padding(.vertical, 10)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationDestination(for: VideoItem.self) { item in
            DetailView(item: item)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("输入片名搜索", text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { Task { await search() } }
                if !key.isEmpty {
                    Button {
                        key = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button("搜索") {
                Task { await search() }
            }
            .buttonStyle(.borderedProminent)
            .tint(animeAccent)
            .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || loading)
        }
        .padding(.top, 4)
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("搜索历史")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Spacer()
                Button("清空") {
                    history = []
                    UserDefaults.standard.set([], forKey: "search_history")
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(history, id: \.self) { h in
                        ChipButton(title: h, selected: false) {
                            key = h
                            Task { await search() }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    private func saveHistory(_ q: String) {
        var h = history.filter { $0 != q }
        h.insert(q, at: 0)
        if h.count > 20 { h = Array(h.prefix(20)) }
        history = h
        UserDefaults.standard.set(h, forKey: "search_history")
    }

    @MainActor
    private func search() async {
        let q = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty || loading { return }
        loading = true
        errorMsg = nil
        searched = true
        items = []
        page = 1
        saveHistory(q)
        do {
            items = try await APIClient.shared.search(q, page: 1)
        } catch {
            errorMsg = error.localizedDescription
        }
        loading = false
    }

    @MainActor
    private func loadMore() async {
        let q = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty || loading { return }
        loading = true
        let next = page + 1
        do {
            let more = try await APIClient.shared.search(q, page: next)
            let existing = Set(items.map { $0.id })
            let fresh = more.filter { !existing.contains($0.id) }
            if fresh.isEmpty {
                items = items
            } else {
                items.append(contentsOf: fresh)
                page = next
            }
        } catch {
            errorMsg = error.localizedDescription
        }
        loading = false
    }
}
