import Foundation
import CoreLocation

/// Everything Keepsake knows about one photo. Built on the phone and never uploaded.
struct PhotoRecord: Codable, Identifiable, Equatable {
    struct Label: Codable, Equatable {
        let name: String
        let confidence: Double
    }

    /// A Codable, Equatable stand-in for CLLocationCoordinate2D.
    struct Coordinate: Codable, Equatable {
        let latitude: Double
        let longitude: Double

        var clCoordinate: CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        }
    }

    let id: String              // PHAsset.localIdentifier
    var date: Date?
    var coordinate: Coordinate? // GPS location embedded in the photo, if present
    var place: String?          // e.g. "Rockefeller Center, New York", found when the photo is opened
    var labels: [Label]         // what Vision sees, e.g. "dog" at 0.93
    var text: String            // words Vision reads in the photo
    var personalLabels: [String] = []   // what the user adds, e.g. "Sam"
    var readerVersion: Int?     // which ImageAnalyzer.version read this photo
}
