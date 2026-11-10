import XCTest
import AppKit
@testable import Aether

final class WatermarkTests: XCTestCase {
    private func wallpaper(source: URL? = nil, origin: WallpaperOrigin? = nil) -> Wallpaper {
        Wallpaper(title: "Test", collection: "Test", category: .nature, kind: .staticImage,
            sourceURL: source, palette: .init(primary: "000000", secondary: "000000", accent: "FFFFFF"),
            variants: [], contentOrigin: origin)
    }

    func testLegacyCatalogAndPersonalLibraryRemainCompatible() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let bundled = try decoder.decode(Wallpaper.self, from: encoder.encode(wallpaper()))
        let local = try decoder.decode(Wallpaper.self, from: encoder.encode(wallpaper(source: URL(fileURLWithPath: "/tmp/personal.jpg"))))
        XCTAssertTrue(bundled.requiresWatermark)
        XCTAssertFalse(local.requiresWatermark)
        XCTAssertNil(local.contentOrigin)
    }

    func testDownloadedPackProvenanceSurvivesLibraryRoundTrip() throws {
        let downloaded = wallpaper(source: URL(fileURLWithPath: "/tmp/downloaded.jpg"), origin: .downloadedPack)
        let restored = try JSONDecoder().decode(Wallpaper.self, from: JSONEncoder().encode(downloaded))
        XCTAssertEqual(restored.contentOrigin, .downloadedPack)
        XCTAssertTrue(restored.requiresWatermark)
    }

    @MainActor
    func testPersonalImportIsStoredWithoutCatalogWatermark() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("personal.png")
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: file)
        let library = WallpaperLibrary(storageDirectory: folder.appendingPathComponent("Library"))
        let imported = await library.importWallpaper(from: file)
        let item = try XCTUnwrap(imported)
        XCTAssertEqual(item.contentOrigin, .personal)
        XCTAssertFalse(item.requiresWatermark)
        XCTAssertNotEqual(item.sourceURL, file)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    @MainActor
    func testPackImportRetainsOriginAcrossRelaunch() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("pack.png")
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: file)
        let storage = folder.appendingPathComponent("Library")
        let library = WallpaperLibrary(storageDirectory: storage)
        let imported = await library.importWallpaper(from: file, contentOrigin: .downloadedPack)
        let id = try XCTUnwrap(imported).id
        let relaunched = WallpaperLibrary(storageDirectory: storage)
        let restored = try XCTUnwrap(relaunched.wallpaper(id: id))
        XCTAssertEqual(restored.contentOrigin, .downloadedPack)
        XCTAssertTrue(restored.requiresWatermark)
    }

    @MainActor
    func testPosterWatermarkCreatesChangedCopyWithoutChangingOriginalPixels() throws {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 640, pixelsHigh: 360,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let original = try XCTUnwrap(rep.cgImage)
        let before = try XCTUnwrap(NSBitmapImageRep(cgImage: original).representation(using: .png, properties: [:]))
        let copy = try WallpaperWatermarkView.posterCopy(of: original)
        XCTAssertEqual(copy.width, original.width)
        XCTAssertEqual(copy.height, original.height)
        let after = try XCTUnwrap(NSBitmapImageRep(cgImage: original).representation(using: .png, properties: [:]))
        let watermarked = try XCTUnwrap(NSBitmapImageRep(cgImage: copy).representation(using: .png, properties: [:]))
        XCTAssertEqual(before, after)
        XCTAssertNotEqual(before, watermarked)
    }
}
