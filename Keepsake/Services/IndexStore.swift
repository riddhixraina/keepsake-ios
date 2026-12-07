import Foundation

/// Saves the photo index to one encrypted file that stays on this phone and out of iCloud backups.
actor IndexStore {
    private let url: URL

    init(url: URL = URL.applicationSupportDirectory.appending(path: "index.json")) {
        self.url = url
    }

    func load() -> [String: PhotoRecord] {
        guard let data = try? Data(contentsOf: url),
              let records = try? JSONDecoder().decode([PhotoRecord].self, from: data) else { return [:] }
        return Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
    }

    func save(_ records: [PhotoRecord]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: url, options: [.atomic, .completeFileProtection])
        var file = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try file.setResourceValues(values)
    }
}
