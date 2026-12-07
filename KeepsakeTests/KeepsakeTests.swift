import XCTest
@testable import Keepsake

final class QueryParserTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()
    private lazy var parser = QueryParser(now: day(2026, 12, 7), calendar: calendar)

    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }
    private func start(_ text: String) -> DateComponents {
        calendar.dateComponents([.year, .month, .day], from: parser.parse(text).dates!.start)
    }

    func testDropsFillerWordsAndPlurals() {
        XCTAssertEqual(parser.parse("Show me photos of dogs and beaches").terms, ["dog", "beach"])
    }
    func testLastSummer() {
        let query = parser.parse("dogs from last summer")
        XCTAssertEqual(query.terms, ["dog"])
        XCTAssertEqual(start("dogs from last summer"), DateComponents(year: 2026, month: 6, day: 1))
        XCTAssertEqual(calendar.component(.month, from: query.dates!.end), 9)
    }
    func testUnfinishedSeasonUsesTheOneThatEnded() {
        // On Dec 7 2026 this winter has only just begun, and the last finished one began in Dec 2025.
        XCTAssertEqual(start("last winter"), DateComponents(year: 2025, month: 12, day: 1))
    }
    func testWinterStillRunningInJanuary() {
        parser.now = day(2027, 1, 15)
        XCTAssertEqual(start("last winter"), DateComponents(year: 2025, month: 12, day: 1))
    }
    func testMonthWithAndWithoutYear() {
        XCTAssertEqual(start("cats in March 2024"), DateComponents(year: 2024, month: 3, day: 1))
        XCTAssertEqual(start("cats in March"), DateComponents(year: 2026, month: 3, day: 1))
    }
    func testYearYesterdayAndLastMonth() {
        XCTAssertEqual(start("2023"), DateComponents(year: 2023, month: 1, day: 1))
        XCTAssertEqual(start("yesterday"), DateComponents(year: 2026, month: 12, day: 6))
        XCTAssertEqual(start("last month"), DateComponents(year: 2026, month: 11, day: 1))
    }
    func testWhenQuestionWantsLatest() {
        let query = parser.parse("When did I last see Sam?")
        XCTAssertTrue(query.wantsLatest)
        XCTAssertEqual(query.terms, ["sam"])
        XCTAssertNil(query.dates)
    }
    func testEmptyAndFillerOnly() {
        XCTAssertTrue(parser.parse("  ").isEmpty)
        XCTAssertTrue(parser.parse("show me photos").isEmpty)
    }
    
    
    func testLastWeekendQuery() {
        let query = parser.parse("Show me photos from last weekend")

        XCTAssertEqual(query.terms, [])
        XCTAssertNotNil(query.dates)

        XCTAssertEqual(
            start("Show me photos from last weekend"),
            DateComponents(year: 2026, month: 12, day: 5)
        )

        XCTAssertEqual(
            calendar.component(.day, from: query.dates!.end),
            7
        )
    }
    
    
    func testLastWeekendOnASunday() {
        parser.now = day(2026, 12, 6)
        XCTAssertEqual(start("last weekend"), DateComponents(year: 2026, month: 11, day: 28))
    }

    func testSpendIsNotASearchTerm() {
        XCTAssertEqual(parser.parse("Where did I spend my last weekend?").terms, [])
    }

    func testLastWeekendPreservesSearchTerms() {
        let query = parser.parse("Show me photos of dogs from last weekend")

        XCTAssertEqual(query.terms, ["dog"])

        XCTAssertEqual(
            start("Show me photos of dogs from last weekend"),
            DateComponents(year: 2026, month: 12, day: 5)
        )
    }


}

final class SearchEngineTests: XCTestCase {
    private let engine = SearchEngine(similarity: { $0 == "puppy" && $1 == "dog" ? 0.8 : 0 })

    private func photo(_ id: String, _ labels: [String: Double] = [:], mine: [String] = [], text: String = "", at time: Double = 0) -> PhotoRecord {
        PhotoRecord(id: id, date: Date(timeIntervalSince1970: time),
                    labels: labels.map { .init(name: $0.key, confidence: $0.value) }, text: text, personalLabels: mine)
    }
    private func ids(_ query: ParsedQuery, _ photos: [PhotoRecord]) -> [String] { engine.search(query, in: photos).map(\.id) }

    func testEmptyQueryFindsNothing() {
        XCTAssertEqual(ids(ParsedQuery(), [photo("a", ["dog": 0.9])]), [])
    }
    func testRanksBySourceOfEvidence() {
        let photos = [photo("text", text: "DOG park"), photo("vision", ["dog": 0.9]), photo("mine", mine: ["My Dog"]), photo("none", ["cat": 0.9])]
        XCTAssertEqual(ids(ParsedQuery(terms: ["dog"]), photos), ["mine", "vision", "text"])
    }
    func testPhotosMatchingMoreWordsComeFirst() {
        let photos = [photo("one", mine: ["Sam"]), photo("both", ["beach": 0.5, "dog": 0.5])]
        XCTAssertEqual(ids(ParsedQuery(terms: ["dog", "beach", "sam"]), photos), ["both", "one"])
    }
    func testCloseMeaningMatchesAndSaysWhy() {
        let result = engine.search(ParsedQuery(terms: ["puppy"]), in: [photo("a", ["dog": 0.9])])
        XCTAssertEqual(result.first?.reasons, ["Close to dog"])
    }
    func testFindsAPhotoByItsPlace() {
        var tree = photo("tree")
        tree.place = "Rockefeller Center, New York"
        let result = engine.search(ParsedQuery(terms: ["rockefeller"]), in: [tree, photo("other")])
        XCTAssertEqual(result.map(\.id), ["tree"])
        XCTAssertEqual(result.first?.reasons, ["Taken at Rockefeller Center, New York"])
    }
    func testPartOfAWordIsNotAMatch() {
        XCTAssertEqual(ids(ParsedQuery(terms: ["cat"]), [photo("a", ["cathedral": 0.9])]), [])
    }
    func testDateFilterExcludesItsEnd() {
        let range = DateInterval(start: Date(timeIntervalSince1970: 100), end: Date(timeIntervalSince1970: 200))
        let photos = [photo("before", at: 99), photo("in", at: 100), photo("end", at: 200)]
        XCTAssertEqual(ids(ParsedQuery(dates: range), photos), ["in"])
    }
    func testLatestMustMatchEveryWordNewestFirst() {
        let photos = [photo("old", ["dog": 0.9], mine: ["Sam"], at: 1), photo("new", ["dog": 0.4], mine: ["Sam"], at: 2), photo("wrong", mine: ["Sam"], at: 3)]
        XCTAssertEqual(ids(ParsedQuery(terms: ["sam", "dog"], wantsLatest: true), photos), ["new", "old"])
    }
}

final class IndexStoreTests: XCTestCase {
    func testSavesLoadsAndStaysOutOfBackups() async throws {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString + "/index.json")
        let store = IndexStore(url: url)
        let record = PhotoRecord(id: "a", date: Date(timeIntervalSince1970: 5), labels: [.init(name: "dog", confidence: 0.9)], text: "hi", personalLabels: ["Sam"])
        try await store.save([record])
        let loaded = await IndexStore(url: url).load()
        XCTAssertEqual(loaded, ["a": record])
        XCTAssertEqual(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }
    func testMissingOrBrokenFileStartsEmpty() async throws {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let missing = await IndexStore(url: url).load()
        XCTAssertTrue(missing.isEmpty)
        try Data("not json".utf8).write(to: url)
        let broken = await IndexStore(url: url).load()
        XCTAssertTrue(broken.isEmpty)
    }
}
