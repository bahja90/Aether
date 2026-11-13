import Foundation

struct DisplayProfile: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let pixelWidth: Int
    let pixelHeight: Int
    let scaleFactor: Double
    let isMain: Bool
    var maximumFramesPerSecond: Int? = nil
    var legacyID: String? = nil
    var isPortrait: Bool { pixelHeight > pixelWidth }

    static func orientedPixels(width: Int, height: Int, portrait: Bool) -> (width: Int, height: Int) {
        let short = max(1, min(width, height))
        let long = max(1, max(width, height))
        return portrait ? (short, long) : (long, short)
    }

    var aspectRatio: Double {
        guard pixelHeight > 0 else { return 16.0 / 9.0 }
        return Double(pixelWidth) / Double(pixelHeight)
    }

    var classification: String {
        let long = max(pixelWidth, pixelHeight)
        let short = max(1, min(pixelWidth, pixelHeight))
        if Double(long) / Double(short) >= 2.1 { return "Ultrawide" }
        if long >= 7600 { return "8K" }
        if long >= 6000 { return "6K" }
        if long >= 5000 { return "5K" }
        if long >= 3800 { return "4K" }
        if scaleFactor > 1 { return "Retina" }
        return "Standard"
    }

    var resolutionLabel: String { "\(pixelWidth) × \(pixelHeight) · \(classification)\(isPortrait ? " · Portrait" : "")" }
}

struct DisplayAssignment: Codable, Hashable {
    var displayID: String
    var wallpaperID: UUID
    var scalingMode: WallpaperScalingMode
    var playbackRate: Float
    var cropPosition: CropPosition? = nil
}

