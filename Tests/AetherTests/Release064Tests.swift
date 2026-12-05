import AppKit
import XCTest
@testable import Aether

/// 0.64 stage 1: plainer wording, effects waking up at once, starting at login without the
/// window, the macOS desktop picture following Aether and a screen saver per display.
final class Release064Tests: XCTestCase {
    // MARK: Screen savers per display

    func testScreenSaverSettingsSavedByEarlierVersionsStillLoad() throws {
        let old = Data(#"{"isEnabled":true,"minutes":10}"#.utf8)
        let settings = try JSONDecoder().decode(IdleScreenSettings.self, from: old)
        XCTAssertTrue(settings.isEnabled)
        XCTAssertEqual(settings.minutes, 10)
        XCTAssertNil(settings.screenSavers)
        XCTAssertNil(settings.screenSaver(for: "display-1"), "no choice means the desktop wallpaper shows")
    }

    func testEachDisplayKeepsItsOwnScreenSaver() throws {
        var settings = IdleScreenSettings()
        let first = UUID(), second = UUID()
        settings.setScreenSaver(first, for: "built-in")
        settings.setScreenSaver(second, for: "studio")
        XCTAssertEqual(settings.screenSaver(for: "built-in"), first)
        XCTAssertEqual(settings.screenSaver(for: "studio"), second)
        settings.setScreenSaver(nil, for: "built-in")
        XCTAssertNil(settings.screenSaver(for: "built-in"))
        XCTAssertEqual(settings.screenSaver(for: "studio"), second)
        settings.setScreenSaver(nil, for: "studio")
        XCTAssertNil(settings.screenSavers, "nothing chosen is stored as nothing, like earlier versions")

        settings.setScreenSaver(first, for: "studio")
        let decoded = try JSONDecoder().decode(IdleScreenSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded, settings)
    }

    func testScreenSaverIsAPageInTheSidebarNotInSettings() {
        XCTAssertEqual(SidebarSection.screenSaver.navGroup, .screenSaver)
        XCTAssertFalse(SidebarSection.screenSaver.isGallery)
        XCTAssertEqual(SidebarSection(storageKey: "screensaver"), .screenSaver, "remembered between launches")
        XCTAssertEqual(SidebarSection.screenSaver.title, "Screen Saver")
        XCTAssertNil(SettingsSection(rawValue: "screenSaver"), "Settings has no Screen Saver section: each setting lives in one place")
    }

    // MARK: macOS desktop picture

    func testDesktopCopyFileNamesArePerDisplayWallpaperAndWatermark() {
        let wallpaper = UUID()
        let name = DesktopStandIn.fileName(displayID: "ABC/12:3 4", wallpaperID: wallpaper, watermarked: false)
        XCTAssertEqual(name, "ABC_12_3_4-\(wallpaper.uuidString)-c50x50.jpg")
        XCTAssertFalse(name.contains("/"))
        XCTAssertNotEqual(name, DesktopStandIn.fileName(displayID: "ABC/12:3 4", wallpaperID: UUID(), watermarked: false),
                          "a new file per wallpaper, so macOS notices the change")
        XCTAssertEqual(DesktopStandIn.fileName(displayID: "A", wallpaperID: wallpaper, watermarked: true),
                       "A-\(wallpaper.uuidString)-c50x50-w.jpg", "removing the watermark makes a new copy")
        XCTAssertEqual(DesktopStandIn.maximumSize, 3840)
    }

    // MARK: Plainer wording

    func testVisibleTextNoLongerMentionsInternalNames() throws {
        let views = try Self.sources(in: "Sources/Aether/Views")
        for (name, text) in views {
            XCTAssertFalse(text.contains("\"R2"), "\(name) shows the storage provider's name")
            XCTAssertFalse(text.contains("Download All"), "\(name) still has Download All")
            XCTAssertFalse(text.contains("Refresh Catalog"), "\(name) still says Refresh Catalog")
        }
    }

    // MARK: Helpers

    private static func sources(in folder: String) throws -> [(String, String)] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent(folder)
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        return try files.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }
}
