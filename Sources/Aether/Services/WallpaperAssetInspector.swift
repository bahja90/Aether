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
    var nominalFrameRate: Double? = nil
    var warnings: [String]

    var resolution: String { "\(pixelWidth) × \(pixelHeight)" }
    var durationLabel: String? {
        duration.map { String(format: "%.1f seconds", $0) }
    }
    var fileSizeLabel: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
    var isReady: Bool { warnings.isEmpty }

    // An estimate for constant-rate sources, not a measured render/decode rate.
    func estimatedFrameRate(at playbackRate: Float) -> Double? {
        guard let nominalFrameRate, nominalFrameRate.isFinite, nominalFrameRate > 0,
              playbackRate.isFinite, playbackRate > 0 else { return nil }
        return nominalFrameRate * Double(playbackRate)
    }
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
        let nominalFrameRate = try await track.load(.nominalFrameRate)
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
            nominalFrameRate: nominalFrameRate.isFinite && nominalFrameRate > 0 ? Double(nominalFrameRate) : nil,
            warnings: warnings
        )
    }

    private static func resolutionWarnings(width: Int, height: Int) -> [String] {
        var warnings: [String] = []
        if max(width, height) < 2560 || min(width, height) < 1440 {
            warnings.append("Below the recommended 2560 × 1440 minimum.")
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

