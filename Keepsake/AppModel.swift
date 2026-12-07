import Observation
import Photos

/// App state: the photo index, the search text and the results.
@MainActor @Observable
final class AppModel {
    enum Access { case unknown, granted, denied }

    var query = "" { didSet { if query != oldValue { runSearch() } } }
    private(set) var access = Access.unknown
    private(set) var results: [SearchResult] = []
    private(set) var parsed = ParsedQuery()
    private(set) var records: [String: PhotoRecord] = [:]
    private(set) var remaining = 0
    var problem: String?

    private let store = IndexStore()
    private let engine = SearchEngine()
    private var isIndexing = false
    private var loaded = false
    private var searchTask: Task<Void, Never>?

    var recent: [PhotoRecord] {
        records.values.sorted { ($0.date ?? .distantPast, $0.id) > ($1.date ?? .distantPast, $1.id) }
    }

    /// Loads the saved index, then reads only photos that are new since last time.
    func refresh() async {
        guard !isIndexing else { return }
        isIndexing = true
        defer { isIndexing = false; remaining = 0 }

        if !loaded { records = await store.load(); loaded = true }
        let status = await PhotoLibrary.requestAccess()
        access = status == .authorized || status == .limited ? .granted : .denied
        guard access == .granted else { return }

        let assets = PhotoLibrary.allPhotos()
        let ids = Set(assets.map(\.localIdentifier))
        records = records.filter { ids.contains($0.key) }   // forget deleted photos
        for id in ids where records[id] != nil && records[id]?.coordinate == nil {   // add places to photos read earlier
            records[id]?.coordinate = PhotoLibrary.coordinate(for: id)
        }

        let new = assets.filter { records[$0.localIdentifier]?.readerVersion != ImageAnalyzer.version }
        remaining = new.count
        var failures = 0
        for (count, asset) in new.enumerated() {
            if Task.isCancelled { break }
            if let image = await PhotoLibrary.image(for: asset.localIdentifier, side: 2048) {
                do {
                    let seen = try await ImageAnalyzer.analyze(image)
                    records[asset.localIdentifier] = PhotoRecord(id: asset.localIdentifier, date: asset.creationDate,
                                                                 coordinate: PhotoLibrary.coordinate(for: asset.localIdentifier),
                                                                 place: records[asset.localIdentifier]?.place,
                                                                 labels: seen.labels, text: seen.text,
                                                                 personalLabels: records[asset.localIdentifier]?.personalLabels ?? [],
                                                                 readerVersion: ImageAnalyzer.version)
                } catch { failures += 1 }
            }
            remaining -= 1
            if count % 25 == 24 { await save() }   // keep progress if the app is closed midway
        }
        if failures > 0 { problem = "Couldn't read \(failures) photos. Pull down to try again." }
        await save()
        runSearch()
    }

    func setPersonalLabels(_ labels: [String], for id: String) {
        records[id]?.personalLabels = labels
        runSearch()
        Task { await save() }
    }

    /// Finds a photo's place name the first time it is opened. Asks Apple only about that one photo,
    /// so the app never sends out everywhere the user has been.
    func findPlace(for id: String) async {
        guard let record = records[id], record.place == nil, let coordinate = record.coordinate,
              let place = await PhotoLibrary.placeName(at: coordinate) else { return }
        records[id]?.place = place
        runSearch()
        await save()
    }

    private func save() async {
        do { try await store.save(Array(records.values)) } catch { problem = "Couldn't save the photo index." }
    }

    private func runSearch() {
        searchTask?.cancel()
        let query = QueryParser().parse(query), records = Array(records.values), engine = engine
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(150))   // wait for a pause in typing
            guard !Task.isCancelled else { return }
            let found = await Task.detached { engine.search(query, in: records) }.value
            guard !Task.isCancelled else { return }
            parsed = query
            results = found
        }
    }
}
