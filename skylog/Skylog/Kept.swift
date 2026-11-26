import Foundation

/// What was looked up once and need not be asked again at every start: where a stay is, how long a way takes,
/// a forecast. Kept in the app's cache folder (iOS may clear it when space runs short; then it is simply asked again).
@MainActor
enum Kept {
    private struct Entry: Codable {
        let at: Date
        let data: Data
    }

    private static var areas: [String: [String: Entry]] = [:]

    private static func file(_ area: String) -> URL {
        URL.cachesDirectory.appending(path: "kept-\(area).json")
    }

    private static func load(_ area: String) -> [String: Entry] {
        if let known = areas[area] { return known }
        let read = (try? Data(contentsOf: file(area))).flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
        areas[area] = read
        return read
    }

    static func get<T: Decodable>(_ area: String, _ key: String, maxAge: TimeInterval) -> T? {
        guard let entry = load(area)[key], Date().timeIntervalSince(entry.at) < maxAge else { return nil }
        return try? JSONDecoder().decode(T.self, from: entry.data)
    }

    static func set<T: Encodable>(_ area: String, _ key: String, _ value: T) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        var all = load(area)
        all[key] = Entry(at: Date(), data: data)
        // the oldest go when it gets many
        if all.count > 400 { for old in all.sorted(by: { $0.value.at < $1.value.at }).prefix(100) { all[old.key] = nil } }
        areas[area] = all
        if let out = try? JSONEncoder().encode(all) { try? out.write(to: file(area), options: .atomic) }
    }
}
