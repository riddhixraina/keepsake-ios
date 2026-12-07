import Foundation

/// A search sentence split into things to look for and a time range.
struct ParsedQuery: Equatable {
    var terms: [String] = []
    var dates: DateInterval?
    /// True for "when did I last see..." questions, which want one answer: the newest match.
    var wantsLatest = false

    var isEmpty: Bool { terms.isEmpty && dates == nil }
}

/// Turns "show me dogs from last summer" into terms ["dog"] plus a date range.
struct QueryParser {
    var now = Date()
    var calendar = Calendar.current

    private static let stopWords: Set<String> = [
        "a", "an", "the", "me", "my", "i", "we", "our", "show", "find", "get", "give", "see", "saw",
        "photo", "picture", "pic", "image", "of", "with", "in", "on", "at", "from", "and", "or",
        "some", "any", "all", "please", "to", "was", "were", "did", "do", "when", "where", "what",
        "have", "is", "are", "that", "last", "time", "during", "for", "taken", "this", "spend",
    ]
    private static let months = ["january", "february", "march", "april", "may", "june", "july",
                                 "august", "september", "october", "november", "december"]
    /// Northern-hemisphere seasons: first month, always three months long.
    private static let seasons = ["spring": 3, "summer": 6, "fall": 9, "autumn": 9, "winter": 12]

    func parse(_ text: String) -> ParsedQuery {
        var words = Self.words(in: text)
        var query = ParsedQuery()
        query.wantsLatest = words.starts(with: ["when"]) || text.lowercased().contains("last time")
        query.dates = takeDates(from: &words)

        for word in words.map(Self.singular) where !Self.stopWords.contains(word) {
            if !query.terms.contains(word) { query.terms.append(word) }
        }
        return query
    }

    static func words(in text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    /// Small plural rule so "dogs", "beaches" and "parties" match "dog", "beach" and "party".
    static func singular(_ word: String) -> String {
        guard word.count > 3 else { return word }
        if word.hasSuffix("ies") { return word.dropLast(3) + "y" }
        if ["ches", "shes", "xes", "sses"].contains(where: word.hasSuffix) { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !["ss", "us", "is"].contains(where: word.hasSuffix) { return String(word.dropLast()) }
        return word
    }

    // MARK: - Dates

    /// Finds the first date phrase, removes its words and returns its range.
    private func takeDates(from words: inout [String]) -> DateInterval? {
        for i in words.indices {
            let word = words[i]
            let previous = i > 0 ? words[i - 1] : ""
            
            // "last weekend" means the most recently completed Saturday and Sunday.
            if word == "weekend", previous == "last" {
                words.removeSubrange((i - 1)...i)

                let today = calendar.startOfDay(for: now)
                let weekday = calendar.component(.weekday, from: today)

                // Sunday = 1, Monday = 2, ..., Saturday = 7.
                // On Saturday or Sunday, this weekend is not over, so use the one before.
                let daysBack = weekday == 7 ? 7 : (weekday == 1 ? 8 : weekday)

                guard let saturday = calendar.date(
                    byAdding: .day,
                    value: -daysBack,
                    to: today
                ),
                let monday = calendar.date(
                    byAdding: .day,
                    value: 2,
                    to: saturday
                ) else {
                    return nil
                }

                return DateInterval(start: saturday, end: monday)
            }
            
            let nextYear = i + 1 < words.count ? Self.year(words[i + 1]) : nil

            if word == "today" || word == "yesterday" {
                words.remove(at: i)
                let day = calendar.date(byAdding: .day, value: word == "today" ? 0 : -1, to: now)!
                return calendar.dateInterval(of: .day, for: day)
            }
            if let unit = ["week": Calendar.Component.weekOfYear, "month": .month, "year": .year][word],
               previous == "last" || previous == "this" {
                words.removeSubrange((i - 1)...i)
                let day = calendar.date(byAdding: unit, value: previous == "last" ? -1 : 0, to: now)!
                return calendar.dateInterval(of: unit, for: day)
            }
            if let month = Self.seasons[word] {
                return span(month, 3, nextYear, at: i, in: &words, current: previous == "this")
            }
            // "may" is also a verb, so it needs a hint that it is a month.
            if let index = Self.months.firstIndex(of: word),
               word != "may" || nextYear != nil || ["in", "last", "from", "this"].contains(previous) {
                return span(index + 1, 1, nextYear, at: i, in: &words, current: previous == "this")
            }
            if let year = Self.year(word) {
                words.remove(at: i)
                return interval(year: year, month: 1, months: 12)
            }
        }
        return nil
    }

    private func span(_ month: Int, _ length: Int, _ year: Int?, at i: Int, in words: inout [String],
                      current: Bool) -> DateInterval? {
        words.removeSubrange(i...(year == nil ? i : i + 1))
        if let year { return interval(year: year, month: month, months: length) }
        let thisYear = calendar.component(.year, from: now)
        guard !current, let candidate = interval(year: thisYear, month: month, months: length),
              candidate.end > now else {
            return interval(year: thisYear, month: month, months: length)
        }
        // Without a year, use the most recent one that has already finished.
        let lastYear = interval(year: thisYear - 1, month: month, months: length)
        if let lastYear, lastYear.end > now { return interval(year: thisYear - 2, month: month, months: length) }
        return lastYear
    }

    private func interval(year: Int, month: Int, months: Int) -> DateInterval? {
        guard let start = calendar.date(from: DateComponents(year: year, month: month)),
              let end = calendar.date(byAdding: .month, value: months, to: start) else { return nil }
        return DateInterval(start: start, end: end)
    }

    private static func year(_ word: String) -> Int? {
        guard word.count == 4, let year = Int(word), (1990...2100).contains(year) else { return nil }
        return year
    }
}
