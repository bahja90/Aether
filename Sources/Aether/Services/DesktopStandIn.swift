import AppKit
import AVFoundation
import Foundation
import UniformTypeIdentifiers

/// What macOS shows when Aether isn't drawing the desktop: while restarting or shutting down,
/// after quitting or a force quit, on the lock and login screens and in macOS's own screen saver
/// (no app can draw there).
///
/// Aether keeps the macOS desktop picture matched to its wallpaper: the user's own still images
/// as they are (see `SystemDesktopSync`), and everything else (Aether wallpapers, videos, Scenes)
/// as a sharp copy at the display's size. 0.64 used a blurred copy; the owner asked for it to be
/// clear (5 December 2026, ADR 0013). The Aether Engine watermark is drawn into the copy unless it
/// was removed with Support This Art, so the copy never unlocks more than the app does.
enum DesktopStandIn {
    /// The copy is never larger than this on its long side (5K and 6K displays get 4K).
    static let maximumSize = 3840

    static var directory: URL? {
        guard let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                         appropriateFor: nil, create: true) else { return nil }
        let folder = support.appendingPathComponent("Aether/DesktopStandIn", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// What the copy is for. The lock screen and macOS's screen saver show a display's chosen
    /// screen saver (0.64.4); its copy is kept apart from the desktop's, so neither is made again
    /// on every lock and unlock.
    enum Purpose: Sendable {
        case desktop, screenSaver
        var prefix: String { self == .desktop ? "" : "saver-" }
    }

    /// One file per display, wallpaper and watermark state, so macOS notices a change (it caches
    /// by file name) and buying Support This Art produces a new, unmarked copy.
    static func fileName(displayID: String, wallpaperID: UUID, watermarked: Bool, purpose: Purpose = .desktop) -> String {
        "\(purpose.prefix)\(safe(displayID))-\(wallpaperID.uuidString)\(watermarked ? "-w" : "").jpg"
    }

    static func safe(_ displayID: String) -> String {
        String(displayID.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "_" })
    }

    /// The long side for a screen: its real pixel size, at most `maximumSize`.
    static func longSide(for screen: NSScreen) -> Int {
        let pixels = max(screen.frame.width, screen.frame.height) * screen.backingScaleFactor
        return min(maximumSize, max(1280, Int(pixels.rounded())))
    }

    /// Makes (or reuses) the copy for this wallpaper and sets it as the macOS desktop picture of
    /// `screen`. Older copies for the same display are removed.
    @MainActor
    static func apply(source url: URL, isVideo: Bool, watermarked: Bool, wallpaperID: UUID,
                      displayID: String, screen: NSScreen, purpose: Purpose = .desktop) {
        guard let folder = directory else { return }
        let destination = folder.appendingPathComponent(fileName(displayID: displayID, wallpaperID: wallpaperID,
                                                                 watermarked: watermarked, purpose: purpose))
        let prefix = purpose.prefix + safe(displayID) + "-"
        let size = longSide(for: screen)
        Task {
            if !FileManager.default.fileExists(atPath: destination.path) {
                let picture: CGImage? = isVideo
                    ? await frame(of: url, longSide: size)
                    : WidgetBridge.imageThumbnail(url, maximum: size)
                guard var picture else {
                    await DiagnosticsService.shared.record("Desktop copy could not be made")
                    return
                }
                if watermarked, let marked = try? WallpaperWatermarkView.posterCopy(of: picture) { picture = marked }
                writeJPEG(picture, to: destination)
            }
            // Only the newest copy per display (and purpose) is kept.
            if let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) {
                for file in files where file.hasPrefix(prefix) && file != destination.lastPathComponent {
                    try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
                }
            }
            SystemDesktopSync.apply(destination, to: screen, mode: .fill)
        }
    }

    /// A sharp frame from early in a video, at most `longSide` pixels long.
    static func frame(of url: URL, longSide: Int) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: longSide, height: longSide)
        return try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image
    }

    static func writeJPEG(_ image: CGImage, to url: URL) {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        CGImageDestinationFinalize(destination)
    }
}
