import AppKit
import ImageIO
import XCTest
@testable import Aether

final class ProductPolishTests: XCTestCase {
    func testInspectorBreakpointPreservesBothColumnMinimums() {
        for width in [CGFloat(520), 600, 720, 840, 959, 960, 1024, 1440, 2560] {
            if AppLayout.showsInlineDetails(detailWidth: width) {
                XCTAssertGreaterThanOrEqual(width, AppLayout.minimumBrowserWidth
                    + AppLayout.minimumInspectorWidth + AppLayout.splitDividerWidth)
            } else { XCTAssertLessThan(width, 960) }
        }
    }

    func testCompactDetailsSheetFitsShortWindow() {
        for height in [CGFloat(400), 480, 560, 680, 900, 1440] {
            let sheet = AppLayout.detailsSheetHeight(availableHeight: height)
            XCTAssertLessThanOrEqual(sheet + 48, height)
            XCTAssertLessThanOrEqual(sheet, 560)
        }
    }

    @MainActor
    func testInvalidImportClearsProgressAndDoesNotMutateLibrary() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = WallpaperLibrary(storageDirectory: folder)
        let original = library.wallpapers.map(\.id)
        await library.importWallpaper(from: folder.appendingPathComponent("unsupported.txt"))
        XCTAssertNotNil(library.importError)
        XCTAssertFalse(library.isImporting)
        XCTAssertNil(library.importingName)
        XCTAssertEqual(library.wallpapers.map(\.id), original)
    }

    @MainActor
    func testImportCopiesSourceAndPersistsLibraryEdits() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("original.png")
        try makePNG(at: source, width: 64, height: 32)
        let store = folder.appendingPathComponent("Library", isDirectory: true)
        let library = WallpaperLibrary(storageDirectory: store)
        await library.importWallpaper(from: source)
        XCTAssertNil(library.importError)
        let item = try XCTUnwrap(library.wallpapers.first(where: { $0.sourceURL != nil }))
        XCTAssertNotEqual(item.sourceURL, source)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(item.sourceURL)), try Data(contentsOf: source))
        library.rename(item, to: "  My Wallpaper  ")
        library.toggleFavorite(item)
        let restored = WallpaperLibrary(storageDirectory: store)
        let saved = try XCTUnwrap(restored.wallpaper(id: item.id))
        XCTAssertEqual(saved.title, "My Wallpaper")
        XCTAssertTrue(saved.isFavorite)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        XCTAssertNil(library.operationError)
    }

    @MainActor
    func testCorruptLibraryIsBackedUpBeforeRecovery() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let corrupt = Data("invalid saved library".utf8)
        try corrupt.write(to: folder.appendingPathComponent("Library.json"))
        let library = WallpaperLibrary(storageDirectory: folder)
        XCTAssertNotNil(library.operationError)
        let backup = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: folder,
            includingPropertiesForKeys: nil).first { $0.lastPathComponent.hasPrefix("Library-recovery-") })
        XCTAssertEqual(try Data(contentsOf: backup), corrupt)
        let repaired = try Data(contentsOf: folder.appendingPathComponent("Library.json"))
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: repaired))
    }

    @MainActor
    func testDeleteRefusesOriginalOutsideLibrary() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let original = folder.appendingPathComponent("source.png")
        try makePNG(at: original, width: 8, height: 8)
        let library = WallpaperLibrary(storageDirectory: folder.appendingPathComponent("Library"))
        var item = Wallpaper.samples[0]; item.sourceURL = original
        XCTAssertThrowsError(try library.delete(item))
        XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
    }

    @MainActor
    func testPreviewCacheDownsamplesWithoutChangingSource() throws {
        let folder = try temporaryFolder()
        defer { PreviewImageCache.clear(); try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("large.png")
        try makePNG(at: source, width: 2048, height: 1024)
        let before = try Data(contentsOf: source)
        let image = try XCTUnwrap(PreviewImageCache.image(at: source))
        let rep = try XCTUnwrap(image.representations.first)
        XCTAssertLessThanOrEqual(max(rep.pixelsWide, rep.pixelsHigh), 1600)
        XCTAssertEqual(Double(rep.pixelsWide) / Double(rep.pixelsHigh), 2, accuracy: 0.01)
        XCTAssertTrue(image === PreviewImageCache.image(at: source))
        PreviewImageCache.clear()
        let decoded = try XCTUnwrap(PreviewImageCache.image(at: source))
        XCTAssertFalse(image === decoded)
        XCTAssertEqual(try Data(contentsOf: source), before)
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Aether-polish-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func makePNG(at url: URL, width: Int, height: Int) throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}
