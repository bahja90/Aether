import XCTest
@testable import Aether

final class Batch41Tests: XCTestCase {
    func testFillCropsLandscapeForPortraitAtChosenAnchor() {
        let source = CGSize(width: 3840, height: 2160)
        let target = CGSize(width: 1080, height: 1920)
        let left = CropLayout.frame(source: source, container: target, mode: .fill, position: .init(x: 0, y: 0.5))
        let right = CropLayout.frame(source: source, container: target, mode: .fill, position: .init(x: 1, y: 0.5))
        XCTAssertEqual(left.minX, 0, accuracy: 0.001)
        XCTAssertEqual(right.maxX, target.width, accuracy: 0.001)
        XCTAssertEqual(left.height, target.height, accuracy: 0.001)
        XCTAssertGreaterThan(left.width, target.width)
    }

    func testFitIgnoresCropAndKeepsEntireImage() {
        let rect = CropLayout.frame(source: CGSize(width: 3840, height: 2160),
            container: CGSize(width: 1080, height: 1920), mode: .fit, position: .init(x: 0, y: 1))
        XCTAssertEqual(rect.midX, 540, accuracy: 0.001)
        XCTAssertEqual(rect.midY, 960, accuracy: 0.001)
        XCTAssertEqual(rect.width, 1080, accuracy: 0.001)
        XCTAssertLessThan(rect.height, 1920)
    }

    func testAssignmentsDecodeWithoutCropAndRetainNewCrop() throws {
        let old = DisplayAssignment(displayID: "1", wallpaperID: UUID(), scalingMode: .fill, playbackRate: 1)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json.removeValue(forKey: "cropPosition")
        let decoded = try JSONDecoder().decode(DisplayAssignment.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(decoded.cropPosition)
        var edited = decoded; edited.cropPosition = .init(x: 0.8, y: 0.2)
        XCTAssertEqual(try JSONDecoder().decode(DisplayAssignment.self, from: JSONEncoder().encode(edited)), edited)
    }

    func testDayNightBoundariesAndOvernightDayRange() {
        var profile = DayNightProfile()
        XCTAssertFalse(profile.isDay(at: 419))
        XCTAssertTrue(profile.isDay(at: 420))
        XCTAssertTrue(profile.isDay(at: 1139))
        XCTAssertFalse(profile.isDay(at: 1140))
        profile.dayMinute = 20 * 60; profile.nightMinute = 6 * 60
        XCTAssertTrue(profile.isDay(at: 0))
        XCTAssertFalse(profile.isDay(at: 12 * 60))
        XCTAssertTrue(profile.isDay(at: 21 * 60))
        profile.dayMinute = profile.nightMinute
        XCTAssertFalse(profile.isValid)
    }

    func testOldAutomationStateDecodesWithoutDayNight() throws {
        let data = Data(#"{"playlists":[],"schedules":[]}"#.utf8)
        let state = try JSONDecoder().decode(AutomationState.self, from: data)
        XCTAssertNil(state.dayNight)
    }

    func testLibrarySortOrdersByNameDateAndPixels() {
        var a = Wallpaper.samples[0]; a.title = "Zebra"; a.importedAt = Date(timeIntervalSince1970: 1)
        var b = Wallpaper.samples[1]; b.title = "Alpine"; b.importedAt = Date(timeIntervalSince1970: 2)
        XCTAssertEqual(LibrarySort.name.sorted([a,b]).first?.id, b.id)
        XCTAssertEqual(LibrarySort.newest.sorted([a,b]).first?.id, b.id)
        XCTAssertEqual(LibrarySort.resolution.sorted([a,b]).first?.id, b.id)
    }

    func testSystemThemeDoesNotForceAnAppearance() {
        XCTAssertNil(AppAppearance.system.colorScheme)
        XCTAssertEqual(AppAppearance.light.colorScheme, .light)
        XCTAssertEqual(AppAppearance.dark.colorScheme, .dark)
    }
}
