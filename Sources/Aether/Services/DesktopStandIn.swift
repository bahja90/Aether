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
        let folder = AppDataLocation.supportFolder.appendingPathComponent("DesktopStandIn", isDirectory: true)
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
    /// The crop point is part of the name too (0.64.5), so moving the crop makes a new copy and
    /// the uncropped copies made by 0.64.2 to 0.64.4 are never reused. A copy of a file that has the
    /// watermark inside the picture says so too (0.66), and so do the person's colours (0.67).
    static func fileName(displayID: String, wallpaperID: UUID, watermarked: Bool, purpose: Purpose = .desktop,
                         crop: CropPosition = .center, burnedIn: Bool = false, look: ColorLook? = nil) -> String {
        let cropTag = "-c\(Int((crop.horizontal * 100).rounded()))x\(Int((crop.vertical * 100).rounded()))"
        return "\(purpose.prefix)\(safe(displayID))-\(wallpaperID.uuidString)\(cropTag)\(look?.fileTag ?? "")\(burnedIn ? "-m" : "")\(watermarked ? "-w" : "").jpg"
    }

    /// Cuts `image` to the display's shape around `anchor` (the wallpaper's crop point, used like
    /// CSS object-position). macOS then shows the whole copy instead of cutting its sides off, so
    /// the watermark in the corner is never cropped (0.64.5).
    static func cropped(_ image: CGImage, toAspect aspect: CGFloat, anchor: CropPosition) -> CGImage {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        guard aspect > 0, width > 0, height > 0 else { return image }
        var rect = CGRect(x: 0, y: 0, width: width, height: height)
        if width / height > aspect + 0.001 {
            rect.size.width = (height * aspect).rounded(.down)
            rect.origin.x = ((width - rect.width) * CGFloat(anchor.horizontal)).rounded()
        } else if width / height < aspect - 0.001 {
            rect.size.height = (width / aspect).rounded(.down)
            rect.origin.y = ((height - rect.height) * CGFloat(anchor.vertical)).rounded()
        } else {
            return image
        }
        return image.cropping(to: rect) ?? image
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
    /// `screen`. Older copies for the same display are removed. `watermarked` draws the mark;
    /// `burnedIn` says that the file already has it (perhaps outside this display's part of it).
    @MainActor
    static func apply(source url: URL, isVideo: Bool, watermarked: Bool, wallpaperID: UUID,
                      displayID: String, screen: NSScreen, purpose: Purpose = .desktop, crop: CropPosition = .center,
                      burnedIn: Bool = false, look: ColorLook? = nil) {
        guard let folder = directory else { return }
        let destination = folder.appendingPathComponent(fileName(displayID: displayID, wallpaperID: wallpaperID,
                                                                 watermarked: watermarked, purpose: purpose, crop: crop,
                                                                 burnedIn: burnedIn, look: look))
        let aspect = screen.frame.height > 0 ? screen.frame.width / screen.frame.height : 0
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
                picture = cropped(picture, toAspect: aspect, anchor: crop)
                // The colours first, the watermark over them.
                if let look { picture = ColorLookFilter.apply(look, to: picture) ?? picture }
                if watermarked {
                    // Without its mark the copy isn't made; macOS keeps the picture it had (0.65.6).
                    guard let marked = try? WallpaperWatermarkView.posterCopy(of: picture) else {
                        await DiagnosticsService.shared.record("Desktop copy could not be marked")
                        return
                    }
                    picture = marked
                }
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
        let generator = AVAssetImageGenerator(asset: UntrustedMedia.video(url))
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
