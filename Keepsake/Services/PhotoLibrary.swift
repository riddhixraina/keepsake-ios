import CoreLocation
import Photos
import UIKit

/// The only place that talks to PhotoKit.
enum PhotoLibrary {
    static func requestAccess() async -> PHAuthorizationStatus {
        await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    static func allPhotos() -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let fetched = PHAsset.fetchAssets(with: .image, options: options)
        return (0..<fetched.count).map(fetched.object(at:))
    }

    /// Never downloads from iCloud, so searching needs no network.
    static func image(for id: String, side: CGFloat, fill: Bool = false) async -> UIImage? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat   // one callback, so the continuation resumes once
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: side, height: side),
                contentMode: fill ? .aspectFill : .aspectFit, options: options
            ) { image, _ in continuation.resume(returning: image) }
        }
    }

    /// Returns the GPS coordinate stored in the photo's EXIF data, or nil if absent.
    static func coordinate(for id: String) -> PhotoRecord.Coordinate? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject,
              let location = asset.location else { return nil }
        return PhotoRecord.Coordinate(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )
    }

    /// A landmark or neighborhood plus the city, never a street address. Needs a connection.
    static func placeName(at coordinate: PhotoRecord.Coordinate) async -> String? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let found = try? await CLGeocoder().reverseGeocodeLocation(location).first else { return nil }
        let area = found.areasOfInterest?.first ?? found.subLocality
        let parts = [area, found.locality].compactMap { $0 }
        return parts.isEmpty ? nil : parts.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ")
    }
}
