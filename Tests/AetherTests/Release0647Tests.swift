import AppKit
import XCTest
@testable import Aether

/// 0.64.7: library card pictures are kept on disk and decoded at the card's size, so scrolling
/// back no longer downloads them again, and the whole gallery fits in memory.
final class Release0647Tests: XCTestCase {
    func testACardOnARetinaScreenDecodesAt640Pixels() {
        // A 282-point card is 564 px wide on a Retina screen.
        XCTAssertEqual(PreviewImageCache.tier(forPixels: 564), 640)
        XCTAssertEqual(PreviewImageCache.tier(forPixels: 641), 960)
        XCTAssertEqual(PreviewImageCache.pixelTiers, [480, 640, 960, 1600, 2400])
    }

    func testEachThumbnailAddressHasItsOwnSafeCacheFile() throws {
        let a = try XCTUnwrap(RemoteWallpaperCatalog.thumbnailCacheFile(for: URL(string: "https://cdn.example/thumbs/a.jpg?v=1")!))
        let again = try XCTUnwrap(RemoteWallpaperCatalog.thumbnailCacheFile(for: URL(string: "https://cdn.example/thumbs/a.jpg?v=1")!))
        let b = try XCTUnwrap(RemoteWallpaperCatalog.thumbnailCacheFile(for: URL(string: "https://cdn.example/thumbs/b.jpg")!))
        XCTAssertEqual(a, again, "the same address always finds the same file")
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(a.pathExtension, "thumb")
        XCTAssertEqual(a.deletingPathExtension().lastPathComponent.count, 64, "a SHA-256 name, safe for any address")
        XCTAssertEqual(a.deletingLastPathComponent().lastPathComponent, "RemoteThumbnails")
        XCTAssertEqual(RemoteWallpaperCatalog.thumbnailCacheLimit, 400)
    }

    @MainActor
    func testCardPicturesAreCachedPerSize() throws {
        let url = URL(string: "https://cdn.example/thumbs/\(UUID().uuidString).jpg")!
        XCTAssertNil(PreviewImageCache.remoteThumbnail(for: url))
        let image = NSImage(size: NSSize(width: 640, height: 360))
        PreviewImageCache.storeRemoteThumbnail(image, for: url, tier: 640)
        XCTAssertNotNil(PreviewImageCache.remoteThumbnail(for: url, maxPixel: 480), "a larger picture serves a smaller card")
        XCTAssertNotNil(PreviewImageCache.remoteThumbnail(for: url, maxPixel: 640))
        XCTAssertNil(PreviewImageCache.remoteThumbnail(for: url, maxPixel: 960), "a bigger view decodes its own")
    }
}
