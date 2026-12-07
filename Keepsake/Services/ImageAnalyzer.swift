import CoreML
import UIKit
import Vision

/// Runs Apple's Vision models on the phone: what is in the photo, and what words appear in it.
enum ImageAnalyzer {
    /// Raise this when reading improves, so photos read by an older version are read again.
    static let version = 2

    static func analyze(_ image: UIImage) async throws -> (labels: [PhotoRecord.Label], text: String) {
        guard let cgImage = image.cgImage else { return ([], "") }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)

        return try await Task.detached(priority: .utility) {
            #if !targetEnvironment(simulator)
            let classify = VNClassifyImageRequest()
            #endif
            let read = VNRecognizeTextRequest()
            read.recognitionLevel = .accurate   // .fast garbles signs and decorative lettering
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation)
            #if targetEnvironment(simulator)
            let labels = try simulatorLabels(handler, read)
            #else
            try handler.perform([classify, read])
            // Keep labels Vision is right about 90% of the time, rather than one fixed cutoff.
            let labels = (classify.results ?? [])
                .filter { $0.hasMinimumRecall(0.01, forPrecision: 0.9) }
                .prefix(25)
                .map { PhotoRecord.Label(name: $0.identifier.replacingOccurrences(of: "_", with: " "),
                                         confidence: Double($0.confidence)) }
            #endif
            let text = (read.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
            return (Array(labels), text)
        }.value
    }

    #if targetEnvironment(simulator)
    /// The iOS 26.2 simulator gives every photo the same labels ("outdoor", "sky") from VNClassifyImageRequest.
    /// Its dog and cat detector works on the CPU, so use that to try the app without a phone.
    private static func simulatorLabels(_ handler: VNImageRequestHandler, _ read: VNRequest) throws -> [PhotoRecord.Label] {
        let animals = VNRecognizeAnimalsRequest()
        for request in [animals, read] {
            for (stage, devices) in try request.supportedComputeStageDevices {
                let cpu = devices.first { if case .cpu = $0 { return true } else { return false } }
                if let cpu { request.setComputeDevice(cpu, for: stage) }
            }
        }
        try handler.perform([animals, read])
        return (animals.results ?? []).flatMap(\.labels).map {
            PhotoRecord.Label(name: $0.identifier.lowercased(), confidence: Double($0.confidence))
        }
    }
    #endif
}

private extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
