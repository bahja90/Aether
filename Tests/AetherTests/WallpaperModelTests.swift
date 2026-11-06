import XCTest
@testable import Aether

final class WallpaperModelTests: XCTestCase {
    func testPackagedCatalogCanBeLocatedAndDecoded() throws {
        let url = try XCTUnwrap(AppResources.url(forResource: "catalog", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let catalog = try JSONDecoder().decode(CatalogManifest.self, from: data)
        XCTAssertFalse(catalog.wallpapers.isEmpty)
        let concepts = catalog.wallpapers.filter { $0.previewResource != nil }
        XCTAssertEqual(concepts.count, 5)
        for wallpaper in concepts {
            let resource = try XCTUnwrap(wallpaper.previewResource)
            let resourceURL = URL(fileURLWithPath: resource)
            let directory = (resource as NSString).deletingLastPathComponent
            XCTAssertNotNil(AppResources.url(
                forResource: resourceURL.deletingPathExtension().lastPathComponent,
                withExtension: resourceURL.pathExtension,
                subdirectory: directory == "." ? nil : directory
            ))
        }
    }

    func testDisplayClassification() {
        let display = DisplayProfile(
            id: "1", name: "4K Display",
            pixelWidth: 3840, pixelHeight: 2160,
            scaleFactor: 2, isMain: true
        )
        XCTAssertEqual(display.classification, "4K")
        XCTAssertEqual(display.resolutionLabel, "3840 × 2160 · 4K")
    }

    func testVariantSelectionAvoidsUpscalingWhenPossible() {
        let display = DisplayProfile(
            id: "1", name: "Studio Display",
            pixelWidth: 5120, pixelHeight: 2880,
            scaleFactor: 2, isMain: true
        )
        let wallpaper = Wallpaper(
            title: "Test", collection: "Test", category: .abstract,
            kind: .staticImage,
            palette: .init(primary: "000000", secondary: "222222", accent: "FFFFFF"),
            variants: [
                .init(pixelWidth: 3840, pixelHeight: 2160, label: "4K"),
                .init(pixelWidth: 5120, pixelHeight: 2880, label: "5K"),
                .init(pixelWidth: 6016, pixelHeight: 3384, label: "6K")
            ]
        )
        XCTAssertEqual(wallpaper.bestVariant(for: display)?.label, "5K")
    }

    func testAssignmentRoundTrip() throws {
        let original = DisplayAssignment(
            displayID: "42",
            wallpaperID: UUID(),
            scalingMode: .fill,
            playbackRate: 0.75
        )
        let data = try JSONEncoder().encode(original)
        XCTAssertEqual(try JSONDecoder().decode(DisplayAssignment.self, from: data), original)
    }

    func testWallpaperLoopRangeRoundTrip() throws {
        let original = Wallpaper(
            title: "Loop", collection: "Tests", category: .abstract,
            kind: .animated,
            palette: .init(primary: "000000", secondary: "222222", accent: "FFFFFF"),
            variants: [.init(pixelWidth: 3840, pixelHeight: 2160, label: "4K")],
            loopStart: 1.25,
            loopEnd: 9.5
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(Wallpaper.self, from: data)
        XCTAssertEqual(decoded.loopStart, 1.25)
        XCTAssertEqual(decoded.loopEnd, 9.5)
    }
}
