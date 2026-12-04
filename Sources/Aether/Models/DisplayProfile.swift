import Foundation
import CoreGraphics

struct DisplayProfile: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let pixelWidth: Int
    let pixelHeight: Int
    let scaleFactor: Double
    let isMain: Bool
    var maximumFramesPerSecond: Int? = nil
    var legacyID: String? = nil
    /// Arrangement in global screen points (System Settings › Displays). Optional so
    /// older saved data and tests without positions still decode.
    var frame: CGRect? = nil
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
    /// Part of one still image spread across every display (optional: older data decodes).
    var spanned: Bool? = nil
}

/// Maps one image across the macOS display arrangement (aspect fill over the bounding box).
enum SpanLayout {
    /// Image-pixel rectangles (top-left origin) that each display should show.
    static func regions(imageSize: CGSize, screens: [(id: String, frame: CGRect)]) -> [String: CGRect] {
        guard imageSize.width > 0, imageSize.height > 0, !screens.isEmpty else { return [:] }
        let bounds = screens.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        guard bounds.width > 0, bounds.height > 0 else { return [:] }
        // Points of the arrangement per image pixel, filling the whole bounding box.
        let scale = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let offsetX = (imageSize.width * scale - bounds.width) / 2
        let offsetY = (imageSize.height * scale - bounds.height) / 2
        var result: [String: CGRect] = [:]
        for screen in screens {
            // AppKit y grows upward; image rows grow downward.
            let x = (screen.frame.minX - bounds.minX + offsetX) / scale
            let y = (bounds.maxY - screen.frame.maxY + offsetY) / scale
            let rect = CGRect(x: x, y: y, width: screen.frame.width / scale, height: screen.frame.height / scale)
                .integral.intersection(CGRect(origin: .zero, size: imageSize))
            if !rect.isEmpty { result[screen.id] = rect }
        }
        return result
    }

    /// For a video spread across every display: where the whole video sits in each display's
    /// own coordinates (points, bottom-left origin, as AppKit views use). Each display shows
    /// the part of this frame that falls inside it, so together they form one picture.
    static func videoFrames(videoSize: CGSize, screens: [(id: String, frame: CGRect)]) -> [String: CGRect] {
        guard videoSize.width > 0, videoSize.height > 0, screens.count > 1 else { return [:] }
        let bounds = screens.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        guard bounds.width > 0, bounds.height > 0 else { return [:] }
        let scale = max(bounds.width / videoSize.width, bounds.height / videoSize.height)
        let size = CGSize(width: videoSize.width * scale, height: videoSize.height * scale)
        let video = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                           width: size.width, height: size.height)
        var result: [String: CGRect] = [:]
        for screen in screens {
            result[screen.id] = video.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
        }
        return result
    }
}



/// Scales the macOS display arrangement into a small canvas for the display map.
enum DisplayArrangement {
    struct Tile: Equatable {
        let id: String
        let rect: CGRect
    }

    /// Fits every display rectangle into `canvas`, preserving relative size and position.
    /// Displays without a known frame are laid out left-to-right after the known ones.
    static func layout(_ displays: [DisplayProfile], in canvas: CGSize, spacing: CGFloat = 6) -> [Tile] {
        guard !displays.isEmpty, canvas.width > 0, canvas.height > 0 else { return [] }
        var frames: [(String, CGRect)] = []
        var cursorX = displays.compactMap(\.frame).map(\.maxX).max() ?? 0
        for display in displays {
            if let frame = display.frame, frame.width > 0, frame.height > 0 {
                frames.append((display.id, frame))
            } else {
                // Unknown position: use the pixel aspect at a nominal 1440-point long edge.
                let long: CGFloat = 1440
                let ratio = CGFloat(display.aspectRatio)
                let size = ratio >= 1 ? CGSize(width: long, height: long / ratio) : CGSize(width: long * ratio, height: long)
                frames.append((display.id, CGRect(origin: CGPoint(x: cursorX, y: 0), size: size)))
                cursorX += size.width
            }
        }
        let bounds = frames.map(\.1).reduce(CGRect.null) { $0.union($1) }
        let scale = min(canvas.width / bounds.width, canvas.height / bounds.height)
        let offsetX = (canvas.width - bounds.width * scale) / 2
        let offsetY = (canvas.height - bounds.height * scale) / 2
        return frames.map { id, frame in
            // AppKit's global coordinates grow upward; SwiftUI's grow downward.
            let x = (frame.minX - bounds.minX) * scale + offsetX
            let y = (bounds.maxY - frame.maxY) * scale + offsetY
            let rect = CGRect(x: x, y: y, width: frame.width * scale, height: frame.height * scale)
                .insetBy(dx: min(spacing / 2, frame.width * scale / 4), dy: min(spacing / 2, frame.height * scale / 4))
            return Tile(id: id, rect: rect)
        }
    }
}
