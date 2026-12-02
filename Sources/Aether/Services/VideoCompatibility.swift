import AVFoundation
import Foundation

/// Preserve native playback whenever possible; normalize only a failed import.
enum VideoCompatibility {
    static let extensions = ["mp4", "mov", "m4v", "hevc", "mkv", "webm", "avi", "m2ts", "mts", "ts", "mpg", "mpeg", "wmv", "flv", "ogv", "3gp", "vob"]

    static func prepare(_ wallpaper: Wallpaper, in directory: URL) async throws -> URL {
        guard let source = wallpaper.sourceURL else { throw Failure.unreadable }
        do {
            _ = try await WallpaperAssetInspector.inspect(wallpaper)
            return source
        } catch is CancellationError { throw CancellationError() }
        catch { /* Try a compatible playback copy, never mutate the original. */ }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let output = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
        var accepted = false
        defer { if !accepted { try? FileManager.default.removeItem(at: output) } }
        let asset = AVURLAsset(url: source)
        if let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality),
           session.supportedFileTypes.contains(.mp4) {
            session.outputURL = output
            session.outputFileType = .mp4
            session.shouldOptimizeForNetworkUse = true
            let export = ExportHandle(session)
            let deadline = DispatchWorkItem { export.cancel() }
            DispatchQueue.global().asyncAfter(deadline: .now() + 300, execute: deadline)
            defer { deadline.cancel() }
            try await withTaskCancellationHandler(operation: {
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    session.exportAsynchronously { continuation.resume() }
                }
                try Task.checkCancellation()
            }, onCancel: { export.cancel() })
        }
        var candidate = wallpaper
        candidate.sourceURL = output
        if (try? await WallpaperAssetInspector.inspect(candidate)) == nil {
            try? FileManager.default.removeItem(at: output)
            // Only a bundled, signed decoder is permitted. Never execute a downloaded helper or PATH binary.
            guard let executable = Bundle.main.url(forAuxiliaryExecutable: "AetherVideoConverter") else {
                throw Failure.decoderUnavailable
            }
            try await Task.detached(priority: .userInitiated) {
                let process = Process()
                process.executableURL = executable
                process.arguments = ["-nostdin", "-v", "error", "-protocol_whitelist", "file,pipe", "-i", source.path,
                    "-map", "0:v:0", "-an", "-sn", "-dn", "-c:v", "h264_videotoolbox", "-b:v", "20000000",
                    "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-y", output.path]
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                try process.run()
                let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 300, execute: timeout)
                defer { timeout.cancel() }
                process.waitUntilExit()
                guard process.terminationStatus == 0 else { throw Failure.unreadable }
                try Task.checkCancellation()
            }.value
            _ = try await WallpaperAssetInspector.inspect(candidate)
        }
        try Task.checkCancellation()
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: output.path)
        accepted = true
        return output
    }

    /// AVAssetExportSession.cancelExport() is thread-safe, but the class is not
    /// annotated Sendable; this box exposes only cancellation to other threads.
    private final class ExportHandle: @unchecked Sendable {
        private let session: AVAssetExportSession
        init(_ session: AVAssetExportSession) { self.session = session }
        func cancel() { session.cancelExport() }
    }

    enum Failure: LocalizedError {
        case decoderUnavailable, unreadable
        var errorDescription: String? {
            switch self {
            case .decoderUnavailable:
                String(localized: "This encoding needs the extended video decoder, which is not included in this build. Export H.264 MP4 and retry. Your original file and current wallpaper are unchanged.")
            case .unreadable:
                String(localized: "This video could not be converted. It may be damaged, encrypted or contain an unsupported codec. Try an unprotected H.264 MP4 export. Your current wallpaper is unchanged.")
            }
        }
    }
}
