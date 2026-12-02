import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import Aether

/// Regression tests for the stability batch: launch-time recovery must not decode
/// full media on the main actor, and metadata helpers must stay correct.
final class StabilityBatchTests: XCTestCase {
    func testImageDimensionsReadHeaderAndHonourRotation() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let upright = folder.appendingPathComponent("upright.jpg")
        let rotated = folder.appendingPathComponent("rotated.jpg")
        try makeJPEG(at: upright, width: 40, height: 20, orientation: 1)
        try makeJPEG(at: rotated, width: 40, height: 20, orientation: 6)
        let a = try XCTUnwrap(WallpaperLibrary.imageDimensions(for: upright))
        let b = try XCTUnwrap(WallpaperLibrary.imageDimensions(for: rotated))
        XCTAssertEqual([a.width, a.height], [40, 20])
        XCTAssertEqual([b.width, b.height], [20, 40])
        XCTAssertNil(WallpaperLibrary.imageDimensions(for: folder.appendingPathComponent("missing.jpg")))
    }

    func testResolutionLabelsAreUnchanged() {
        XCTAssertEqual(WallpaperLibrary.resolutionLabel(width: 7680, height: 4320), "8K")
        XCTAssertEqual(WallpaperLibrary.resolutionLabel(width: 6016, height: 3384), "6K")
        XCTAssertEqual(WallpaperLibrary.resolutionLabel(width: 5120, height: 2880), "5K")
        XCTAssertEqual(WallpaperLibrary.resolutionLabel(width: 2160, height: 3840), "4K")
        XCTAssertEqual(WallpaperLibrary.resolutionLabel(width: 1920, height: 1080), "1920 × 1080")
    }

    func testPaletteUsesDownscaledFrameAndFallsBackSafely() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let red = folder.appendingPathComponent("red.jpg")
        try makeJPEG(at: red, width: 2400, height: 1200, orientation: 1)
        let palette = await WallpaperLibrary.mediaPalette(for: red, kind: .staticImage)
        XCTAssertNotEqual(palette, WallpaperLibrary.placeholderPalette)
        XCTAssertTrue(palette.primary.hasPrefix("F") || palette.primary.hasPrefix("E"), palette.primary)
        let missing = await WallpaperLibrary.mediaPalette(for: folder.appendingPathComponent("none.mov"), kind: .animated)
        XCTAssertEqual(missing, WallpaperLibrary.placeholderPalette)
    }

    @MainActor
    func testRediscoveredImportsGetMetadataAfterLaunch() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let media = folder.appendingPathComponent("Wallpapers", isDirectory: true)
        try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
        try makeJPEG(at: media.appendingPathComponent("Sunset-ABCDEF12.jpg"), width: 64, height: 32, orientation: 1)

        // No Library.json: launch rediscovers the file with header-only metadata.
        let library = WallpaperLibrary(storageDirectory: folder)
        let found = try XCTUnwrap(library.wallpapers.first { $0.remoteAsset == nil && $0.sourceURL != nil })
        XCTAssertEqual(found.title, "Sunset")
        XCTAssertEqual(found.variants.first?.pixelWidth, 64)
        XCTAssertEqual(found.variants.first?.pixelHeight, 32)

        await library.refreshRediscoveredMetadata()
        let refreshed = try XCTUnwrap(library.wallpaper(id: found.id))
        XCTAssertNotEqual(refreshed.palette, WallpaperLibrary.placeholderPalette)
        XCTAssertEqual(refreshed.variants.first?.pixelWidth, 64)

        // The refreshed palette is persisted for the next launch.
        let reopened = WallpaperLibrary(storageDirectory: folder)
        XCTAssertEqual(reopened.wallpaper(id: found.id)?.palette, refreshed.palette)
    }

    private func temporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AetherStability-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeJPEG(at url: URL, width: Int, height: Int, orientation: Int) throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}
