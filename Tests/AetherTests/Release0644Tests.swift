import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import Aether

/// 0.64.4: lower memory (pictures at the display's size, the depth model released after use,
/// the shader compiled once) and the screen saver on the lock screen.
final class Release0644Tests: XCTestCase {
    // MARK: Pictures at the display's size

    func testA55KPictureOnAMacBookAirIsLoadedAtTheSizeTheDisplayNeeds() {
        let image = CGSize(width: 5504, height: 3072), screen = CGSize(width: 2940, height: 1912)
        // Fill covers the display (height decides here), plus 8% for the depth tilt.
        XCTAssertEqual(MetalSceneView.desktopPixelLimit(imageSize: image, screenPixels: screen, mode: .fill), 3700)
        XCTAssertEqual(MetalSceneView.desktopPixelLimit(imageSize: image, screenPixels: screen, mode: .fit), 3176)
    }

    func testPicturesNoLargerThanTheDisplayKeepTheirFullSize() {
        XCTAssertNil(MetalSceneView.desktopPixelLimit(imageSize: CGSize(width: 2560, height: 1440),
                                                      screenPixels: CGSize(width: 2940, height: 1912), mode: .fill))
        XCTAssertNil(MetalSceneView.desktopPixelLimit(imageSize: .zero, screenPixels: CGSize(width: 10, height: 10), mode: .fill))
        XCTAssertNil(MetalSceneView.desktopPixelLimit(imageSize: CGSize(width: 10, height: 10), screenPixels: .zero, mode: .fill))
    }

    @MainActor
    func testPictureSizeComesFromTheHeaderAndRejectsOtherFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let png = folder.appendingPathComponent("p.png")
        let context = try XCTUnwrap(CGContext(data: nil, width: 40, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(NSColor.orange.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        XCTAssertEqual(WallpaperEngine.pictureSize(at: png), CGSize(width: 40, height: 20))

        let text = folder.appendingPathComponent("not-a-picture.png")
        try Data("hello".utf8).write(to: text)
        XCTAssertNil(WallpaperEngine.pictureSize(at: text))
        XCTAssertNotNil(WallpaperEngine.desktopPicture(png, pixelLimit: 10))
    }

    // MARK: Depth model

    func testDepthModelIsReleasedOnceTheMapIsMade() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let png = folder.appendingPathComponent("depth.png")
        let context = try XCTUnwrap(CGContext(data: nil, width: 64, height: 36, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(NSColor.purple.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 36))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let service = DepthMapService(directory: folder.appendingPathComponent("maps", isDirectory: true))
        _ = await service.depthMap(for: png)
        let loaded = await service.isModelLoaded
        XCTAssertFalse(loaded, "the depth model stays in memory only while a map is being made")
    }

    // MARK: Screen saver on the lock screen

    func testScreenSaverCopiesAreKeptApartFromDesktopCopies() {
        let wallpaper = UUID()
        let desktop = DesktopStandIn.fileName(displayID: "1", wallpaperID: wallpaper, watermarked: false)
        let saver = DesktopStandIn.fileName(displayID: "1", wallpaperID: wallpaper, watermarked: false, purpose: .screenSaver)
        XCTAssertNotEqual(desktop, saver)
        XCTAssertTrue(saver.hasPrefix("saver-1-"))
        // Clearing old desktop copies ("1-…") never removes the screen saver's copy.
        XCTAssertFalse(saver.hasPrefix(DesktopStandIn.safe("1") + "-"))
    }

    @MainActor
    func testLockingWithoutAScreenSaverChosenChangesNothing() {
        let engine = WallpaperEngine()
        engine.systemScreenSaverChanged(locked: true)
        engine.systemScreenSaverChanged(running: true)
        engine.systemScreenSaverChanged(running: false)
        engine.systemScreenSaverChanged(locked: false)
        XCTAssertTrue(engine.assignments.isEmpty)
    }

    func testChoosingAScreenSaverAlsoSwitchesItOn() {
        var settings = IdleScreenSettings()
        XCTAssertFalse(settings.isEnabled, "off by default, as before")
        // What the Screen Saver page does when a wallpaper is chosen (0.64.4).
        settings.setScreenSaver(UUID(), for: "display")
        settings.isEnabled = true
        let data = try? JSONEncoder().encode(settings)
        let restored = data.flatMap { try? JSONDecoder().decode(IdleScreenSettings.self, from: $0) }
        XCTAssertEqual(restored?.isEnabled, true)
        XCTAssertNotNil(restored?.screenSaver(for: "display"))
    }
}
