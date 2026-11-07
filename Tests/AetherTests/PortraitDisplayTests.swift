import XCTest
@testable import Aether

final class PortraitDisplayTests: XCTestCase {
    func testRotatedResolutionClassification() {
        for (width, height, expected) in [(2160, 3840, "4K"), (2880, 5120, "5K"), (3384, 6016, "6K")] {
            let display = DisplayProfile(id: "test", name: "Portrait", pixelWidth: width,
                pixelHeight: height, scaleFactor: 1, isMain: false)
            XCTAssertEqual(display.classification, expected)
            XCTAssertTrue(display.isPortrait)
            XCTAssertTrue(display.resolutionLabel.contains("Portrait"))
        }
    }

    func testDisplayModePixelsFollowLogicalRotation() {
        let portrait = DisplayProfile.orientedPixels(width: 3840, height: 2160, portrait: true)
        XCTAssertEqual(portrait.width, 2160)
        XCTAssertEqual(portrait.height, 3840)
        let landscape = DisplayProfile.orientedPixels(width: 2160, height: 3840, portrait: false)
        XCTAssertEqual(landscape.width, 3840)
        XCTAssertEqual(landscape.height, 2160)
    }

    func testPortraitVariantPreferredOverLargerLandscape() {
        var wallpaper = Wallpaper.samples[1]
        wallpaper.variants = [
            .init(pixelWidth: 6016, pixelHeight: 3384, label: "Landscape"),
            .init(pixelWidth: 2160, pixelHeight: 3840, label: "Portrait")
        ]
        let display = DisplayProfile(id: "test", name: "Portrait", pixelWidth: 2160,
            pixelHeight: 3840, scaleFactor: 1, isMain: false)
        XCTAssertEqual(wallpaper.bestVariant(for: display)?.label, "Portrait")
        wallpaper.variants.removeLast()
        XCTAssertEqual(wallpaper.bestVariant(for: display)?.label, "Landscape")
    }

    func testInvalidVariantsAreIgnored() {
        var wallpaper = Wallpaper.samples[1]
        wallpaper.variants = [.init(pixelWidth: 0, pixelHeight: 0, label: "Invalid")]
        let display = DisplayProfile(id: "test", name: "Portrait", pixelWidth: 1080,
            pixelHeight: 1920, scaleFactor: 1, isMain: false)
        XCTAssertNil(wallpaper.bestVariant(for: display))
    }
}
