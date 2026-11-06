import AppKit
import AVFoundation
import Foundation

struct WallpaperAssetReport: Equatable, Sendable {
    var pixelWidth: Int
    var pixelHeight: Int
    var duration: Double?
    var fileSize: Int64
    var codec: String?
    var hasAudio: Bool
    var warnings: [String]

    var resolution: String { "\(pixelWidth) × \(pixelHeight)" }
    var durationLabel: String? {
        duration.map { String(format: "%.1f seconds", $0) }
    }
    var fileSizeLabel: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
    var isReady: Bool { warnings.isEmpty }
}

enum WallpaperAssetInspector {
    static func inspect(_ wallpaper: Wallpaper) async throws -> WallpaperAssetReport {
        guard let url = wallpaper.sourceURL else { throw InspectionFailure.missingFile }
        guard FileManager.default.fileExists(atPath: url.path) else { throw InspectionFailure.missingFile }

        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        let fileSize = Int64(values.fileSize ?? 0)
        guard fileSize > 0 else { throw InspectionFailure.unreadableMedia }

        if wallpaper.kind == .staticImage {
            guard let image = NSImage(contentsOf: url),
                  let representation = image.representations.max(by: { $0.pixelsWide < $1.pixelsWide }) else {
                throw InspectionFailure.unreadableMedia
            }
            let width = max(representation.pixelsWide, 1)
            let height = max(representation.pixelsHigh, 1)
            return WallpaperAssetReport(
                pixelWidth: width,
                pixelHeight: height,
                duration: nil,
                fileSize: fileSize,
                codec: url.pathExtension.uppercased(),
                hasAudio: false,
                warnings: resolutionWarnings(width: width, height: height)
            )
        }

        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw InspectionFailure.unreadableMedia
        }
        let naturalSize = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let transformed = naturalSize.applying(transform)
        guard transformed.width.isFinite, transformed.height.isFinite,
              abs(transformed.width) >= 1, abs(transformed.height) >= 1,
              abs(transformed.width) < 100_000, abs(transformed.height) < 100_000 else {
            throw InspectionFailure.unreadableMedia
        }
        let width = Int(abs(transformed.width))
        let height = Int(abs(transformed.height))
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw InspectionFailure.unreadableMedia }
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let descriptions = try await track.load(.formatDescriptions)
        let codec = descriptions.first.map { fourCC(CMFormatDescriptionGetMediaSubType($0)) }

        var warnings = resolutionWarnings(width: width, height: height)
        if duration < 2 { warnings.append("The video is too short for a comfortable loop.") }
        if duration > 60 { warnings.append("Trim long videos to reduce memory and energy use.") }
        if !audioTracks.isEmpty { warnings.append("The file contains audio; Aether mutes wallpaper playback by default.") }

        return WallpaperAssetReport(
            pixelWidth: width,
            pixelHeight: height,
            duration: duration.isFinite ? duration : nil,
            fileSize: fileSize,
            codec: codec,
            hasAudio: !audioTracks.isEmpty,
            warnings: warnings
        )
    }

    private static func resolutionWarnings(width: Int, height: Int) -> [String] {
        var warnings: [String] = []
        if width < 2560 || height < 1440 {
            warnings.append("Below the recommended 2560 × 1440 minimum.")
        }
        if Double(width) / Double(max(height, 1)) < 1.4 {
            warnings.append("This aspect ratio may require substantial cropping on wide displays.")
        }
        return warnings
    }

    private static func fourCC(_ value: FourCharCode) -> String {
        let bytes = [
            UInt8((value >> 24) & 0xff), UInt8((value >> 16) & 0xff),
            UInt8((value >> 8) & 0xff), UInt8(value & 0xff)
        ]
        return String(bytes: bytes, encoding: .macOSRoman)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown"
    }
}

private enum InspectionFailure: LocalizedError {
    case missingFile
    case unreadableMedia

    var errorDescription: String? {
        switch self {
        case .missingFile: "The wallpaper file is missing."
        case .unreadableMedia: "Aether could not read this media file."
        }
    }
}
