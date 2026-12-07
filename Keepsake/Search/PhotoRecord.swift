import Foundation

/// Everything Keepsake knows about one photo. Built on the phone and never uploaded.
struct PhotoRecord: Codable, Identifiable, Equatable {
    struct Label: Codable, Equatable {
        let name: String
        let confidence: Double
    }

    let id: String              // PHAsset.localIdentifier
    var date: Date?
    var labels: [Label]         // what Vision sees, e.g. "dog" at 0.93
    var text: String            // words Vision reads in the photo
    var personalLabels: [String] = []   // what the user adds, e.g. "Sam"
}
