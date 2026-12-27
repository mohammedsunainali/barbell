import Foundation

/// Search text prepared once per exercise, so typing stays instant over the whole library.
struct SearchIndex: Sendable {
    struct Item: Sendable { let exercise: Exercise, text: String, nameWords: [String] }
    let items: [Item]
    static let builtIn = SearchIndex(ExerciseLibrary.builtIn)
    init(_ list: [Exercise]) {
        items = list.map { e in
            let name = Self.fold(e.n)
            return Item(exercise: e, text: Self.fold(([e.n, e.tg, e.eq, e.bp] + e.sm + e.primaryMuscles.map(\.name) + [e.desc ?? ""]).joined(separator: " ")),
                        nameWords: name.split(whereSeparator: \.isWhitespace).map(String.init))
        }
    }
    static func fold(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).lowercased() }

    /// One letter missing, extra, wrong or swapped with its neighbour. Short words must match exactly.
    static func near(_ a: String, _ b: String) -> Bool {
        let a = Array(a.unicodeScalars), b = Array(b.unicodeScalars)
        guard a.count >= 5, abs(a.count - b.count) <= 1 else { return false }
        var i = 0
        while i < a.count, i < b.count, a[i] == b[i] { i += 1 }
        if i == a.count { return b.count - i <= 1 }
        if a.count == b.count {
            if a[(i + 1)...].elementsEqual(b[(i + 1)...]) { return true }
            return i + 1 < a.count && a[i] == b[i + 1] && a[i + 1] == b[i] && a[(i + 2)...].elementsEqual(b[(i + 2)...])
        }
        return a.count > b.count ? a[(i + 1)...].elementsEqual(b[i...]) : a[i...].elementsEqual(b[(i + 1)...])
    }
}

public extension ExerciseLibrary {
    /// Every word has to match. A word found nowhere in the library may be one typo away from a name;
    /// a correctly spelled one never pulls in its neighbours.
    func search(_ query: String) -> [Exercise] {
        let tokens = SearchIndex.fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        let items = SearchIndex(Array(custom.values).sorted { $0.n < $1.n }).items + SearchIndex.builtIn.items
        guard !tokens.isEmpty else { return items.map(\.exercise) }
        let fuzzy = Set(tokens.filter { t in !items.contains { $0.text.contains(t) } })
        let hits = items.filter { item in
            tokens.allSatisfy { t in item.text.contains(t) || (fuzzy.contains(t) && item.nameWords.contains { SearchIndex.near(t, $0) }) }
        }
        // Names that hold every word come first, shortest first: "bench press" before its variations.
        func rank(_ i: SearchIndex.Item) -> Int {
            let starts = tokens.allSatisfy { t in i.nameWords.contains { $0.hasPrefix(t) } }
            return starts ? i.nameWords.count : 100
        }
        var ranked: [(rank: Int, order: Int, exercise: Exercise)] = []
        for (i, hit) in hits.enumerated() { ranked.append((rank(hit), i, hit.exercise)) }
        ranked.sort { a, b in a.rank != b.rank ? a.rank < b.rank : a.order < b.order }
        return ranked.map(\.exercise)
    }
}
