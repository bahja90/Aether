import AppKit
import ImageIO
import AVFoundation

/// Bound gallery decoding to preview dimensions, rather than retaining full 6K images.
@MainActor
enum PreviewImageCache {
    private static let remoteImages = NSCache<NSURL, NSImage>()
    static func remoteThumbnail(for url: URL) -> NSImage? { remoteImages.object(forKey: url as NSURL) }
    static func storeRemoteThumbnail(_ image: NSImage, for url: URL) {
        remoteImages.countLimit = 100
        remoteImages.setObject(image, forKey: url as NSURL)
    }

    private static let images: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.totalCostLimit = 64 * 1024 * 1024
        cache.countLimit = 24
        return cache
    }()

    static func image(at url: URL) -> NSImage? {
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            images.removeObject(forKey: url as NSURL); return nil
        }
        if let image = images.object(forKey: url as NSURL) { return image }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary) else { return nil }
        let image = NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width, height: thumbnail.height))
        images.setObject(image, forKey: url as NSURL, cost: thumbnail.width * thumbnail.height * 4)
        return image
    }

    static func clear() { images.removeAllObjects() }

    static func videoPoster(at url: URL) async -> NSImage? {
        if let image = images.object(forKey: url as NSURL) { return image }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 720, height: 720)
        do {
            let result = try await generator.image(at: .zero)
            try Task.checkCancellation()
            let image = NSImage(cgImage: result.image, size: .zero)
            images.setObject(image, forKey: url as NSURL, cost: result.image.width * result.image.height * 4)
            return image
        } catch { return nil }
    }
}

