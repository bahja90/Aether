import AppKit
import CoreImage
import Foundation

/// What macOS shows when Aether isn't drawing the desktop: while restarting or shutting down,
/// after quitting or a force quit, and on the login screen (no app can draw there).
///
/// Aether keeps the macOS desktop picture matched to its wallpaper: the user's own still images
/// as they are (see `SystemDesktopSync`), and everything else (Aether wallpapers, videos, Scenes)
/// as a small, heavily blurred copy. The blur keeps the colours and mood without giving away a
/// usable copy of an artist's work. Owner's choice, 5 December 2026 (ADR 0013).
enum DesktopStandIn {
    /// Long side of the picture the blur is made from. Small on purpose.
    static let sourceSize = 360
    /// Blur strength, in points of the small picture.
    static let blurRadius: Double = 14

    static var directory: URL? {
        guard let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                         appropriateFor: nil, create: true) else { return nil }
        let folder = support.appendingPathComponent("Aether/DesktopStandIn", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// One file per display and wallpaper, so macOS notices the change (it caches by file name).
    static func fileName(displayID: String, wallpaperID: UUID) -> String {
        "\(safe(displayID))-\(wallpaperID.uuidString).jpg"
    }

    static func safe(_ displayID: String) -> String {
        String(displayID.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "_" })
    }

    /// A soft, blurred copy of `image`, the same shape, edges blurred without dark borders.
    static func blurred(_ image: CGImage, radius: Double = blurRadius) -> CGImage? {
        let input = CIImage(cgImage: image)
        let extent = input.extent
        guard extent.width > 0, extent.height > 0 else { return nil }
        let output = input.clampedToExtent()
            .applyingGaussianBlur(sigma: radius)
            .cropped(to: extent)
        return CIContext(options: [.useSoftwareRenderer: false]).createCGImage(output, from: extent)
    }

    /// Makes (or reuses) the stand-in for this wallpaper and sets it as the macOS desktop
    /// picture of `screen`. Older stand-ins for the same display are removed.
    @MainActor
    static func apply(source url: URL, isVideo: Bool, wallpaperID: UUID, displayID: String, screen: NSScreen) {
        guard let folder = directory else { return }
        let destination = folder.appendingPathComponent(fileName(displayID: displayID, wallpaperID: wallpaperID))
        let prefix = safe(displayID) + "-"
        Task {
            if !FileManager.default.fileExists(atPath: destination.path) {
                let picture: CGImage? = isVideo
                    ? await WidgetBridge.videoFrame(url)
                    : WidgetBridge.imageThumbnail(url, maximum: sourceSize)
                // Video frames come larger than 360 px, so the blur grows with the picture.
                let scale = picture.map { Double(max($0.width, $0.height)) / Double(sourceSize) } ?? 1
                guard let picture, let soft = blurred(picture, radius: blurRadius * max(1, scale)) else {
                    await DiagnosticsService.shared.record("Desktop stand-in could not be made")
                    return
                }
                WidgetBridge.writeJPEG(soft, to: destination)
            }
            // Only the newest stand-in per display is kept.
            if let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) {
                for file in files where file.hasPrefix(prefix) && file != destination.lastPathComponent {
                    try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
                }
            }
            SystemDesktopSync.apply(destination, to: screen, mode: .fill)
        }
    }
}
