import AppKit
import CoreGraphics
import XCTest
@testable import Aether

/// 0.64 stage 1: plainer wording, effects waking up at once, starting at login without the
/// window, the blurred macOS desktop picture and a screen saver per display.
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

    func testSettingsHaveAScreenSaverSection() {
        XCTAssertTrue(SettingsSection.allCases.contains(.screenSaver))
        XCTAssertEqual(SettingsSection.allCases.firstIndex(of: .screenSaver), 2, "right after Playback")
    }

    // MARK: Blurred macOS desktop picture

    func testStandInFileNamesArePerDisplayAndWallpaper() {
        let wallpaper = UUID()
        let name = DesktopStandIn.fileName(displayID: "ABC/12:3 4", wallpaperID: wallpaper)
        XCTAssertEqual(name, "ABC_12_3_4-\(wallpaper.uuidString).jpg")
        XCTAssertFalse(name.contains("/"))
        XCTAssertNotEqual(name, DesktopStandIn.fileName(displayID: "ABC/12:3 4", wallpaperID: UUID()),
                          "a new file per wallpaper, so macOS notices the change")
    }

    func testStandInIsTheSameShapeAndSofter() throws {
        let width = 48, height = 24
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width where (x / 4 + y / 4) % 2 == 0 {
                let i = (y * width + x) * 4
                pixels[i] = 255; pixels[i + 1] = 255; pixels[i + 2] = 255; pixels[i + 3] = 255
            }
        }
        for y in 0..<height { for x in 0..<width { pixels[(y * width + x) * 4 + 3] = 255 } }
        let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let sharp = try XCTUnwrap(context.makeImage())
        let soft = try XCTUnwrap(DesktopStandIn.blurred(sharp, radius: 6))
        XCTAssertEqual(soft.width, width)
        XCTAssertEqual(soft.height, height)
        XCTAssertLessThan(Self.contrast(soft), Self.contrast(sharp) * 0.5, "the copy is blurred")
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

    private static func contrast(_ image: CGImage) -> Double {
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let values = stride(from: 0, to: pixels.count, by: 4).map { Double(pixels[$0]) }
        let mean = values.reduce(0, +) / Double(values.count)
        return values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)
    }

    private static func sources(in folder: String) throws -> [(String, String)] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent(folder)
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        return try files.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }
}
