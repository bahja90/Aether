import XCTest
@testable import Aether

final class WallpaperModelTests: XCTestCase {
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
}
