import AppKit
import ImageIO
import XCTest
@testable import Aether

final class ProductPolishTests: XCTestCase {
    func testGalleryColumnsFitEveryWindowWidth() {
        // Includes live-resize widths, a narrow sheet and widths around each column transition.
        for width in stride(from: 280, through: 2560, by: 1) {
            let available = CGFloat(width)
            let content = available - 2 * AppLayout.galleryPadding(width: available)
            let count = AppLayout.galleryColumnCount(contentWidth: content)
            let tile = (content - CGFloat(count - 1) * AppLayout.gallerySpacing) / CGFloat(count)
            XCTAssertGreaterThan(tile, 0)
            XCTAssertLessThanOrEqual(CGFloat(count) * tile + CGFloat(count - 1) * AppLayout.gallerySpacing, content + 0.001)
            if count > 1 { XCTAssertGreaterThanOrEqual(tile, 230) }
            let nextTile = (content - CGFloat(count) * AppLayout.gallerySpacing) / CGFloat(count + 1)
            XCTAssertLessThan(nextTile, 230)
        }
    }

    func testRatingSortUsesAggregatesAndKeepsUnratedLast() {
        var high = Wallpaper.samples[0]; high.title = "High"
        var low = Wallpaper.samples[1]; low.title = "Low"
        var unrated = Wallpaper.samples[2]; unrated.title = "A unrated"
        var tied = Wallpaper.samples[3]; tied.title = "A tied"
        let items = [unrated, low, high, tied]
        let ratings = [high.id: 5.0, low.id: 3.5, tied.id: 5.0]
        XCTAssertEqual(LibrarySort.rating.sorted(items, ratings: ratings).map(\.id), [tied.id, high.id, low.id, unrated.id])
        // A changed aggregate reorders the gallery; invalid/offline values do not invent votes.
        XCTAssertEqual(LibrarySort.rating.sorted(items, ratings: [low.id: 4.0, high.id: .nan, tied.id: 6]).first?.id, low.id)
        XCTAssertEqual(LibrarySort.rating.sorted(items).map(\.id), LibrarySort.name.sorted(items).map(\.id))
    }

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
    func testDuplicateSavedIDsAreBackedUpInsteadOfCrashing() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("source.png")
        try makePNG(at: source, width: 8, height: 8)
        let store = folder.appendingPathComponent("Library")
        let library = WallpaperLibrary(storageDirectory: store)
        let result = await library.importWallpaper(from: source)
        let imported = try XCTUnwrap(result)
        let stateURL = store.appendingPathComponent("Library.json")
        var state = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: stateURL)) as? [String: Any])
        var items = try XCTUnwrap(state["imported"] as? [[String: Any]])
        items.append(try XCTUnwrap(items.first)); state["imported"] = items
        let damaged = try JSONSerialization.data(withJSONObject: state)
        try damaged.write(to: stateURL)
        let recovered = WallpaperLibrary(storageDirectory: store)
        XCTAssertNotNil(recovered.operationError)
        XCTAssertEqual(Set(recovered.wallpapers.map(\.id)).count, recovered.wallpapers.count)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(imported.sourceURL).path))
        let backup = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: store, includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("Library-recovery-") })
        XCTAssertEqual(try Data(contentsOf: backup), damaged)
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

