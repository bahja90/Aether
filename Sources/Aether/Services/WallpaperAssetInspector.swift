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
        do { return try await inspectMedia(wallpaper) }
        catch is CancellationError { throw CancellationError() }
        catch let error as InspectionFailure { throw error }
        catch let error as UntrustedMedia.Failure { throw error }
        catch let error as ImportFileType.Failure { throw error }
        catch { throw InspectionFailure.unreadableMedia }
    }

    private static func inspectMedia(_ wallpaper: Wallpaper) async throws -> WallpaperAssetReport {
        guard let url = wallpaper.sourceURL else { throw InspectionFailure.missingFile }
        guard FileManager.default.fileExists(atPath: url.path) else { throw InspectionFailure.missingFile }

        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        let fileSize = Int64(values.fileSize ?? 0)
        guard fileSize > 0 else { throw InspectionFailure.unreadableMedia }

        if wallpaper.kind == .staticImage {
            // The format and size are checked from the header before the pixels are decoded.
            guard let size = try UntrustedMedia.checkedImageSize(of: url), UntrustedMedia.decodes(url) else {
                throw InspectionFailure.unreadableMedia
            }
            let (width, height) = size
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

        let asset = UntrustedMedia.video(url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw InspectionFailure.unreadableMedia
        }
        try Task.checkCancellation()
        try await Task.detached(priority: .userInitiated) {
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ])
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else { throw InspectionFailure.cannotDecode }
            reader.add(output)
            defer { reader.cancelReading() }
            let timeout = DispatchWorkItem { reader.cancelReading() }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 10, execute: timeout)
            defer { timeout.cancel() }
            guard reader.startReading(),
                  let sample = output.copyNextSampleBuffer(),
                  CMSampleBufferGetImageBuffer(sample) != nil else {
                throw InspectionFailure.cannotDecode
            }
            try Task.checkCancellation()
        }.value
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
    case cannotDecode

    var errorDescription: String? {
        switch self {
        case .missingFile: String(localized: "The wallpaper file is missing.")
        case .unreadableMedia: String(localized: "Aether can’t read this file. For a video, save it again as an MP4 (H.264 or HEVC), then import it again. Your current wallpaper is unchanged.")
        case .cannotDecode: String(localized: "Aether can’t play this video. Save it again as an MP4 (H.264 or HEVC) in your video app, then import it again; renaming the file won’t help. Your current wallpaper is unchanged.")
        }
    }
}


