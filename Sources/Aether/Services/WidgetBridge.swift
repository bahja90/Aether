import AppKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import WidgetKit

/// Shares "now showing" with the desktop widget through Aether's app group, and listens for the
/// widget's Next and Pause buttons. The buttons send a Darwin notification with no data; the
/// widget never reads the library or any file outside the shared container.
@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()
    nonisolated static let nextNotification = "com.bahja90.aether.widget.next"
    nonisolated static let pauseNotification = "com.bahja90.aether.widget.pause"
    nonisolated static let thumbnailName = WidgetSnapshot.thumbnailName

    private var handler: ((HotKeyManager.Action) -> Void)?
    private var lastWallpaperID: UUID?
    private var lastState = ""
    private var thumbnailTask: Task<Void, Never>?

    /// The app group from Info.plist (`$(TeamIdentifierPrefix)com.bahja90.aether.shared`).
    /// Missing in development builds, which simply skip the widget.
    nonisolated static var groupID: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "AetherAppGroup") as? String,
              !value.isEmpty, !value.contains("$(") else { return nil }
        return value
    }

    private var defaults: UserDefaults? { Self.groupID.flatMap { UserDefaults(suiteName: $0) } }
    private var container: URL? {
        Self.groupID.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    }

    func start(_ handler: @escaping (HotKeyManager.Action) -> Void) {
        guard self.handler == nil else { return }
        self.handler = handler
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        for name in [Self.nextNotification, Self.pauseNotification] {
            CFNotificationCenterAddObserver(center, nil, { _, _, name, _, _ in
                guard let raw = name?.rawValue else { return }
                let value = raw as String
                Task { @MainActor in WidgetBridge.shared.received(value) }
            }, name as CFString, nil, .deliverImmediately)
        }
    }

    private func received(_ name: String) {
        switch name {
        case Self.nextNotification: handler?(.next)
        case Self.pauseNotification: handler?(.pause)
        default: break
        }
    }

    /// Called once at every launch (update safety, 0.65): the next `publish` writes everything
    /// again and makes a new picture even when nothing changed, and the widget reloads now. This
    /// replaces whatever an older version or a missed reload left behind.
    func republish() {
        lastState = ""
        lastWallpaperID = nil
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Writes the current wallpaper's title, pause state and a small picture for the widget.
    func publish(wallpaper: Wallpaper?, paused: Bool, displayCount: Int) {
        guard let defaults else { return }
        let state = "\(wallpaper?.id.uuidString ?? "-")|\(paused)|\(displayCount)"
        guard state != lastState else { return }
        lastState = state
        WidgetSnapshot(title: wallpaper?.title, animated: wallpaper?.kind == .animated, paused: paused,
                       displays: displayCount, updated: Date(),
                       appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
            .write(to: defaults)
        // The new title shows at once (#48); the picture follows when it is ready.
        WidgetCenter.shared.reloadAllTimelines()
        if wallpaper?.id != lastWallpaperID {
            lastWallpaperID = wallpaper?.id
            refreshThumbnail(for: wallpaper)
        }
    }

    private func refreshThumbnail(for wallpaper: Wallpaper?) {
        thumbnailTask?.cancel()
        guard let container else { return }
        let destination = container.appendingPathComponent(Self.thumbnailName)
        guard let wallpaper, let url = wallpaper.playableURL else {
            try? FileManager.default.removeItem(at: destination)
            WidgetCenter.shared.reloadAllTimelines()
            return
        }
        let isVideo = wallpaper.kind == .animated
        // Catalog wallpapers usually have their card picture on disk already: reading that small
        // JPEG is much faster than decoding a 5K original or a video frame (#48).
        let cachedCard = wallpaper.remoteAsset.flatMap { RemoteWallpaperCatalog.thumbnailCacheFile(for: $0.thumbnailURL) }
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        thumbnailTask = Task.detached(priority: .userInitiated) {
            let image: CGImage?
            if let cachedCard, let card = Self.imageThumbnail(cachedCard) { image = card }
            else { image = isVideo ? await Self.videoFrame(url) : Self.imageThumbnail(url) }
            guard !Task.isCancelled else { return }
            if let image { Self.writeJPEG(image, to: destination) }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    nonisolated static func imageThumbnail(_ url: URL, maximum: Int = 700) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximum
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    nonisolated static func videoFrame(_ url: URL) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 700, height: 700)
        return try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image
    }

    nonisolated static func writeJPEG(_ image: CGImage, to url: URL) {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        CGImageDestinationFinalize(destination)
    }
}
