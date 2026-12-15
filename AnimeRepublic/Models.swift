import Foundation

struct Channel: Identifiable, Hashable {
    let id: String
    let name: String
    let types: [String]
    let years: [String]
    let areas: [String]
}

struct VideoItem: Identifiable, Hashable {
    let id: String
    let name: String
    let pic: String
    let remarks: String
    let year: String
    let area: String
    let type: String
}

struct Part {
    let play: String
    let playZh: String
    let eps: [String]
}

struct VideoDetail {
    let id: String
    let name: String
    let pic: String
    let year: String
    let area: String
    let remarks: String
    let actor: String
    let director: String
    let content: String
    let type: String
    let parts: [Part]
}

struct PlayAddr: Identifiable, Hashable {
    let id = UUID()
    let desc: String
    let title: String
    let url: String
    let codec: String
    let fmt: String

    var displayName: String {
        var name = desc.isEmpty ? "默认" : desc
        if codec.uppercased() == "H265" && !name.uppercased().contains("265") {
            name += " · H265"
        }
        return name
    }
}

struct SourceLine: Identifiable, Hashable {
    let id: String
    let name: String
    let play: String
    let quality: String
    let eps: [String]
}

struct PlayRequest: Identifiable {
    let id = UUID()
    let vid: String
    let play: String
    let ep: String
    let quality: String
    let title: String
}

enum AnimeError: LocalizedError {
    case badResponse(String)
    case api(String)

    var errorDescription: String? {
        switch self {
        case .badResponse(let msg): return msg
        case .api(let msg): return msg
        }
    }
}
