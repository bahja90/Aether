import AppKit
import AVFoundation

/// 0.65.4: what Next would show is decoded ahead of time, off the main thread, so Next changes
/// every screen at once. Without it a large still was decoded during the change and a video
/// waited for its decoder to start, which took up to a few seconds on some wallpapers.
///
/// A still is kept at the size its display needs; a video as its first frame, shown until the
/// video itself is ready. Only the next wallpaper for each display is kept (a few tens of MB).
@MainActor
final class PreparedWallpapers {
    struct Key: Hashable, Sendable {
        let url: URL
        /// The picture's long side in pixels.
        let pixels: Int
        /// Where a video starts (its loop start); 0 for a still.
        let start: Double
    }

    static let limit = 4
    private var images: [Key: CGImage] = [:]
    private var tasks: [Key: Task<Void, Never>] = [:]

    var preparedKeys: Set<Key> { Set(images.keys) }

    func image(for key: Key) -> CGImage? { images[key] }

    /// Keeps exactly `wanted` (at most `limit`): drops the rest and decodes what is missing.
    func prepare(_ wanted: [(key: Key, isVideo: Bool)]) {
        var seen = Set<Key>()
        let items = wanted.filter { seen.insert($0.key).inserted }.prefix(Self.limit)
        let keys = Set(items.map(\.key))
        for key in Array(images.keys) where !keys.contains(key) { images.removeValue(forKey: key) }
        for (key, task) in tasks where !keys.contains(key) {
            task.cancel()
            tasks.removeValue(forKey: key)
        }
        for item in items where images[item.key] == nil && tasks[item.key] == nil {
            let key = item.key, isVideo = item.isVideo
            tasks[key] = Task { [weak self] in
                let image = isVideo ? await Self.firstFrame(key) : await Self.picture(key)
                guard !Task.isCancelled, let self else { return }
                self.tasks.removeValue(forKey: key)
                if let image { self.images[key] = image }
            }
        }
    }

    func removeAll() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        images.removeAll()
    }

    /// The same decode the desktop uses (`PreviewImageCache.downsample`), done in the background.
    nonisolated static func picture(_ key: Key) async -> CGImage? {
        await Task.detached(priority: .userInitiated) {
            PreviewImageCache.downsample(url: key.url, maxPixel: key.pixels)
        }.value
    }

    /// The exact frame the video starts on, so the change to the moving video is seamless.
    nonisolated static func firstFrame(_ key: Key) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: UntrustedMedia.video(key.url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: key.pixels, height: key.pixels)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let time = CMTime(seconds: max(0, key.start), preferredTimescale: 60000)
        return try? await generator.image(at: time).image
    }
}
