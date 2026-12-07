import Foundation
import NaturalLanguage

struct SearchResult: Identifiable, Equatable {
    let record: PhotoRecord
    let score: Double
    /// Why this photo matched, shown to the user so a result is never a black box.
    let reasons: [String]
    var id: String { record.id }
}

/// Ranks photos for a query. Pure logic with no Apple photo APIs, so it is easy to test.
struct SearchEngine {
    /// How alike two words are, 0 to 1. Tests replace this with a fake.
    var similarity: (String, String) -> Double = SearchEngine.appleSimilarity

    func search(_ query: ParsedQuery, in records: [PhotoRecord]) -> [SearchResult] {
        guard !query.isEmpty else { return [] }
        var cache: [String: Double] = [:]

        let found = records.compactMap { record -> (result: SearchResult, matched: Int)? in
            if let dates = query.dates {
                guard let date = record.date, date >= dates.start, date < dates.end else { return nil }
            }
            let hits = query.terms.compactMap { best($0, in: record, cache: &cache) }
            guard query.terms.isEmpty || !hits.isEmpty else { return nil }
            let result = SearchResult(record: record, score: hits.map(\.score).reduce(0, +),
                                      reasons: hits.map(\.reason))
            return (result, hits.count)
        }

        let newestFirst: (PhotoRecord, PhotoRecord) -> Bool = {
            ($0.date ?? .distantPast, $0.id) > ($1.date ?? .distantPast, $1.id)
        }
        if query.wantsLatest {
            // "When did I last see X and Y" must match every word, or the answer would be wrong.
            return found.filter { $0.matched == query.terms.count }.map(\.result)
                .sorted { newestFirst($0.record, $1.record) }
        }
        return found.sorted { a, b in
            if a.matched != b.matched { return a.matched > b.matched }
            if a.result.score != b.result.score { return a.result.score > b.result.score }
            return newestFirst(a.result.record, b.result.record)
        }.map(\.result)
    }

    /// The strongest evidence for one word: the user's own label, then what Vision saw,
    /// then the place, then text in the photo, then a word with a close meaning.
    private func best(_ term: String, in record: PhotoRecord,
                      cache: inout [String: Double]) -> (score: Double, reason: String)? {
        for label in record.personalLabels where Self.tokens(label).contains(term) {
            return (3, "You labeled it \(label)")
        }
        let seen = record.labels.filter { Self.tokens($0.name).contains(term) }
        if let label = seen.max(by: { $0.confidence < $1.confidence }) {
            return (1 + label.confidence, "Looks like \(label.name)")
        }
        if let place = record.place, Self.tokens(place).contains(term) {
            return (1, "Taken at \(place)")
        }
        if Self.tokens(record.text).contains(term) {
            return (1, "Has the word \u{201C}\(term)\u{201D}")
        }
        let close = record.labels.map { label -> (Double, String) in
            let key = term + "|" + label.name
            let value = cache[key] ?? similarity(term, label.name)
            cache[key] = value
            return (value * label.confidence, label.name)
        }.filter { $0.0 >= 0.35 }.max { $0.0 < $1.0 }
        return close.map { ($0.0, "Close to \($0.1)") }
    }

    private static func tokens(_ text: String) -> Set<String> {
        Set(QueryParser.words(in: text).map(QueryParser.singular))
    }

    private static let embedding = NLEmbedding.wordEmbedding(for: .english)

    static func appleSimilarity(_ a: String, _ b: String) -> Double {
        guard let embedding, embedding.contains(a), embedding.contains(b) else { return 0 }
        // Cosine distance runs from 0 (same) to 2 (opposite).
        return max(0, 1 - embedding.distance(between: a, and: b, distanceType: .cosine))
    }
}
