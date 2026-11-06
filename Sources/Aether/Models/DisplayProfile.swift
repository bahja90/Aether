import Foundation

struct DisplayProfile: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let pixelWidth: Int
    let pixelHeight: Int
    let scaleFactor: Double
    let isMain: Bool

    var aspectRatio: Double {
        guard pixelHeight > 0 else { return 16.0 / 9.0 }
        return Double(pixelWidth) / Double(pixelHeight)
    }

    var classification: String {
        if aspectRatio >= 2.1 { return "Ultrawide" }
        if pixelWidth >= 6000 { return "6K" }
        if pixelWidth >= 5000 { return "5K" }
        if pixelWidth >= 3800 { return "4K" }
        if scaleFactor > 1 { return "Retina" }
        return "Standard"
    }

    var resolutionLabel: String { "\(pixelWidth) × \(pixelHeight) · \(classification)" }
}

struct DisplayAssignment: Codable, Hashable {
    var displayID: String
    var wallpaperID: UUID
    var scalingMode: WallpaperScalingMode
    var playbackRate: Float
}
