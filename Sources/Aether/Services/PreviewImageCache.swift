import AppKit
import ImageIO
import AVFoundation

/// Bound gallery decoding to preview dimensions, rather than retaining full 5K–6K images.
/// Pictures are decoded off the main thread at the size they are shown (rounded up to a few
/// fixed sizes so one decode serves many cards), and the caches are limited by memory, not count.
@MainActor
enum PreviewImageCache {
    /// Decode sizes in pixels on the longest side. Cards use the small ones; the details panel
    /// and Studio use the larger ones. Nothing is decoded at full resolution for previews.
    nonisolated static let pixelTiers = [480, 640, 960, 1600, 2400] // 640 since 0.64.5: a card on a Retina screen

    /// The smallest tier that is at least `pixels` wide, so a 300-point card on a Retina
    /// screen (600 px) decodes at 960 px instead of the original 5504 px.
    nonisolated static func tier(forPixels pixels: CGFloat) -> Int {
        let needed = Int(pixels.rounded(.up))
        return pixelTiers.first { $0 >= needed } ?? pixelTiers.last!
    }

    /// Library card pictures, decoded at the card's size (0.64.5: about 0.9 MB each at 640 px,
    /// so 48 MB holds the whole gallery; before, 960 px pictures in 32 MB held only about 16).
    private static let remoteImages: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = 48 * 1024 * 1024
        cache.countLimit = 400
        return cache
    }()
    /// A cached card picture at least `maxPixel` long (any size when `maxPixel` is 0). Never decodes.
    static func remoteThumbnail(for url: URL, maxPixel: Int = 0) -> NSImage? {
        for tier in pixelTiers where tier >= maxPixel {
            if let image = remoteImages.object(forKey: key(url, tier)) { return image }
        }
        return nil
    }
    static func storeRemoteThumbnail(_ image: NSImage, for url: URL, tier: Int) {
        let cost = image.representations.first.map { $0.pixelsWide * $0.pixelsHigh * 4 } ?? 0
        remoteImages.setObject(image, forKey: key(url, tier), cost: cost)
    }

    private static let images: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = 64 * 1024 * 1024 // 0.64.4: was 96 MB; a screenful of cards is about 30 MB
        cache.countLimit = 300
        return cache
    }()

    private static func key(_ url: URL, _ tier: Int) -> NSString { "\(url.absoluteString)#\(tier)" as NSString }

    /// A cached preview, if one is ready at this size or larger. Never decodes.
    static func cachedImage(at url: URL, maxPixel: Int) -> NSImage? {
        for tier in pixelTiers where tier >= maxPixel {
            if let image = images.object(forKey: key(url, tier)) { return image }
        }
        return nil
    }

    /// Decodes a preview off the main thread at the tier for `maxPixel`.
    static func image(at url: URL, maxPixel: Int) async -> NSImage? {
        let tier = tier(forPixels: CGFloat(maxPixel))
        if let cached = cachedImage(at: url, maxPixel: tier) { return cached }
        let decoded = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard FileManager.default.isReadableFile(atPath: url.path) else { return nil }
            // A small copy on disk is much quicker than the full-size original (0.64.9).
            let copy = PreviewDiskCache.file(for: url, tier: tier)
            if let copy, let stored = PreviewDiskCache.read(copy, maxPixel: tier) { return stored }
            let image = downsample(url: url, maxPixel: tier)
            if let copy, let image { PreviewDiskCache.write(image, to: copy) }
            return image
        }.value
        guard let decoded, !Task.isCancelled else { return nil }
        let image = makeImage(decoded)
        images.setObject(image, forKey: key(url, tier), cost: decoded.width * decoded.height * 4)
        return image
    }

    /// Synchronous preview for places that need an image at once (drag images, the menu bar).
    /// Decodes at 1600 px at most.
    static func image(at url: URL) -> NSImage? {
        guard FileManager.default.isReadableFile(atPath: url.path) else { return nil }
        if let cached = cachedImage(at: url, maxPixel: 1600) { return cached }
        guard let decoded = downsample(url: url, maxPixel: 1600) else { return nil }
        let image = makeImage(decoded)
        images.setObject(image, forKey: key(url, 1600), cost: decoded.width * decoded.height * 4)
        return image
    }

    /// Wraps a decoded picture in an NSImage whose bitmap reports its real pixel size.
    /// `NSImage(cgImage:size:)` creates a snapshot that can report twice the pixels on Retina screens.
    nonisolated static func makeImage(_ cgImage: CGImage) -> NSImage {
        let rep = NSBitmapImageRep(cgImage: cgImage)
        let image = NSImage(size: NSSize(width: cgImage.width, height: cgImage.height))
        image.addRepresentation(rep)
        return image
    }

    /// ImageIO thumbnail decode: reads only what is needed for `maxPixel` and never keeps the
    /// full-size bitmap in memory.
    nonisolated static func downsample(url: URL, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ] as CFDictionary)
    }

    /// Downsampled decode of downloaded thumbnail data (catalog cards), off the main thread.
    static func decodeThumbnail(_ data: Data, maxPixel: Int) async -> NSImage? {
        let decoded = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
            else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel
            ] as CFDictionary)
        }.value
        return decoded.map(makeImage)
    }

    /// Frees every cached preview, for example when the main window closes.
    static func clear() {
        images.removeAllObjects()
        remoteImages.removeAllObjects()
        returnFreedMemory()
    }

    /// Memory the app frees stays reserved for it until macOS asks for it back, so Activity
    /// Monitor keeps showing it. After the window closes, hand it back right away (0.64.5).
    static func returnFreedMemory() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            DispatchQueue.global(qos: .utility).async { _ = malloc_zone_pressure_relief(nil, 0) }
        }
    }

    static func videoPoster(at url: URL) async -> NSImage? {
        let posterKey = key(url, 0)
        if let image = images.object(forKey: posterKey) { return image }
        // A stored poster avoids opening the video at all (0.64.9).
        let copy = PreviewDiskCache.file(for: url, tier: 960, kind: "poster")
        if let copy, let stored = await Task.detached(priority: .userInitiated, operation: { PreviewDiskCache.read(copy, maxPixel: 960) }).value {
            let image = makeImage(stored)
            images.setObject(image, forKey: posterKey, cost: stored.width * stored.height * 4)
            return image
        }
        let generator = AVAssetImageGenerator(asset: UntrustedMedia.video(url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 960)
        do {
            let result = try await generator.image(at: .zero)
            try Task.checkCancellation()
            let image = makeImage(result.image)
            images.setObject(image, forKey: posterKey, cost: result.image.width * result.image.height * 4)
            if let copy {
                let poster = result.image
                Task.detached(priority: .utility) { PreviewDiskCache.write(poster, to: copy) }
            }
            return image
        } catch { return nil }
    }
}

/// Tells hover effects that the gallery is scrolling, so cards don't start videos or glow while
/// they slide under a still pointer. Watches scroll-wheel and trackpad events in the app.
@MainActor
enum ScrollActivity {
    private(set) static var isScrolling = false
    private static var monitor: Any?
    private static var settle: Task<Void, Never>?
    /// Called once when scrolling starts (the gallery stops its hover preview here).
    static var onStart: (@MainActor () -> Void)?

    static func startMonitoring() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            // Only Sendable values leave the main-actor closure; NSEvent is not Sendable.
            MainActor.assumeIsolated { ScrollActivity.noteScroll() }
            return event
        }
    }

    static func noteScroll() {
        if !isScrolling {
            isScrolling = true
            onStart?()
        }
        settle?.cancel()
        settle = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            isScrolling = false
        }
    }
}
