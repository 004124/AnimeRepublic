import Foundation
import SwiftUI

// MARK: - 收藏与播放历史（本地持久化）

struct FavAnime: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let pic: String
    let remark: String
    let year: String
    let area: String
    var addedAt: Double
    var siteSubID: String? = nil
    var siteKey: String? = nil
    var siteName: String? = nil

    var item: AnimeItem {
        AnimeItem(id: id, name: name, pic: pic, remark: remark, year: year, area: area,
                  siteSubID: siteSubID ?? "", siteKey: siteKey ?? "", siteName: siteName ?? "")
    }
}

struct WatchRecord: Codable, Hashable, Identifiable {
    var id: String { animeId }
    let animeId: String
    let name: String
    let pic: String
    var sourceName: String
    var play: String
    var quality: String
    var episode: Int
    var position: Double
    var duration: Double
    var updatedAt: Double
    /// 播放时所在订阅/站点，历史记录点击详情时按该源加载，而不是当前首页源
    var siteSubID: String? = nil
    var siteKey: String? = nil
    var siteName: String? = nil

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, position / duration))
    }

    var residualText: String {
        let pos = Int(max(0, position))
        let dur = Int(max(0, duration))
        return String(format: "%d:%02d / %d:%02d", pos / 60, pos % 60, dur / 60, dur % 60)
    }
}

final class AnimeLibrary: ObservableObject {
    @Published private(set) var favorites: [FavAnime] = []
    @Published private(set) var history: [WatchRecord] = []

    private let favKey = "anime.favorites.v1"
    private let historyKey = "anime.history.v1"

    init() {
        load()
    }

    private func load() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: favKey),
           let list = try? JSONDecoder().decode([FavAnime].self, from: data) {
            favorites = list
        }
        if let data = defaults.data(forKey: historyKey),
           let list = try? JSONDecoder().decode([WatchRecord].self, from: data) {
            history = list.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    private func persistFavorites() {
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: favKey)
        }
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    // MARK: 收藏

    func isFavorite(_ id: String) -> Bool {
        favorites.contains { $0.id == id }
    }

    func toggleFavorite(_ item: AnimeItem) {
        if isFavorite(item.id) {
            favorites.removeAll { $0.id == item.id }
        } else {
            favorites.insert(FavAnime(id: item.id,
                                      name: item.name,
                                      pic: item.pic,
                                      remark: item.remark,
                                      year: item.year,
                                      area: item.area,
                                      addedAt: Date().timeIntervalSince1970,
                                      siteSubID: item.siteSubID.isEmpty ? nil : item.siteSubID,
                                      siteKey: item.siteKey.isEmpty ? nil : item.siteKey,
                                      siteName: item.siteName.isEmpty ? nil : item.siteName), at: 0)
        }
        persistFavorites()
    }

    func removeFavorite(_ id: String) {
        favorites.removeAll { $0.id == id }
        persistFavorites()
    }

    // MARK: 历史

    func record(for id: String) -> WatchRecord? {
        history.first { $0.animeId == id }
    }

    func upsertHistory(_ record: WatchRecord) {
        history.removeAll { $0.animeId == record.animeId }
        history.insert(record, at: 0)
        if history.count > 200 { history = Array(history.prefix(200)) }
        persistHistory()
    }

    func removeHistory(_ id: String) {
        history.removeAll { $0.animeId == id }
        persistHistory()
    }

    func clearHistory() {
        history = []
        persistHistory()
    }
}

// MARK: - 搜索历史（UserDefaults，最多 12 条）

enum AnimeSearchHistory {
    private static let key = "anime.searchHistory.v1"

    static func list() -> [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    static func add(_ keyword: String) {
        let word = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return }
        var items = list().filter { $0 != word }
        items.insert(word, at: 0)
        if items.count > 12 { items = Array(items.prefix(12)) }
        UserDefaults.standard.set(items, forKey: key)
    }

    static func remove(_ keyword: String) {
        let items = list().filter { $0 != keyword }
        UserDefaults.standard.set(items, forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
