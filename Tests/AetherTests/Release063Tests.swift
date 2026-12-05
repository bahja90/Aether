import XCTest
import Metal
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import Aether

/// 0.63 stage 1: your choice wins, previews at the size shown, displays and Wallpaper Engine import.
final class Release063Tests: XCTestCase {

    // MARK: Your choice wins

    @MainActor
    func testChoosingAWallpaperPausesOnlyThePlaylistsDisplayAndResumeClearsIt() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let automation = AutomationManager(storageDirectory: folder)
        automation.createPlaylist(name: "Calm", wallpaperIDs: [UUID()], intervalMinutes: 30, shuffles: false, displayID: "A")
        let playlist = try XCTUnwrap(automation.playlists.first)
        automation.activate(playlist)

        automation.personChose(on: ["B"])
        XCTAssertTrue(automation.pausedDisplayIDs.isEmpty, "another display doesn't pause the playlist")
        XCTAssertNil(automation.pauseNotice)

        automation.personChose(on: ["A"])
        XCTAssertEqual(automation.pausedDisplayIDs, ["A"])
        XCTAssertTrue(automation.isAutomationPaused)
        XCTAssertNotNil(automation.pauseNotice)

        // The pause survives a relaunch.
        let reloaded = AutomationManager(storageDirectory: folder)
        XCTAssertEqual(reloaded.pausedDisplayIDs, ["A"])

        automation.resume()
        XCTAssertTrue(automation.pausedDisplayIDs.isEmpty)
        XCTAssertNil(automation.pauseNotice)
        XCTAssertFalse(automation.isAutomationPaused)
    }

    @MainActor
    func testStartingThePlaylistAgainResumesIt() throws {
        let automation = AutomationManager(storageDirectory: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString))
        automation.createPlaylist(name: "Night", wallpaperIDs: [UUID()], intervalMinutes: 60, shuffles: true, displayID: "A")
        let playlist = try XCTUnwrap(automation.playlists.first)
        automation.activate(playlist)
        automation.personChose(on: ["A"])
        XCTAssertTrue(automation.isAutomationPaused)
        automation.activate(playlist)
        XCTAssertFalse(automation.isAutomationPaused)
    }

    func testOlderAutomationFilesStillLoad() throws {
        let data = Data(#"{"playlists":[],"schedules":[]}"#.utf8)
        let state = try JSONDecoder().decode(AutomationState.self, from: data)
        XCTAssertNil(state.pausedDisplayIDs)
    }

    // MARK: Previews at the size shown

    func testPreviewTiersRoundUpToAFixedSize() {
        XCTAssertEqual(PreviewImageCache.tier(forPixels: 300), 480)
        XCTAssertEqual(PreviewImageCache.tier(forPixels: 600), 640, "a card on a Retina screen (0.64.7)")
        XCTAssertEqual(PreviewImageCache.tier(forPixels: 960), 960)
        XCTAssertEqual(PreviewImageCache.tier(forPixels: 1700), 2400)
        XCTAssertEqual(PreviewImageCache.tier(forPixels: 9000), 2400, "previews never decode above 2400 px")
    }

    func testA5KPictureIsDecodedAtCardSizeNotFullSize() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        let context = try XCTUnwrap(CGContext(data: nil, width: 5504, height: 3072, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.4, green: 0.2, blue: 0.9, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 5504, height: 3072))
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        defer { try? FileManager.default.removeItem(at: url) }

        let small = try XCTUnwrap(PreviewImageCache.downsample(url: url, maxPixel: 960))
        XCTAssertEqual(max(small.width, small.height), 960)
        XCTAssertLessThan(small.width * small.height * 4, 5504 * 3072 * 4 / 20, "a card preview uses under 5% of the full picture's memory")
    }

    @MainActor
    func testSliderSnapsToItsStepAndStaysInRange() {
        XCTAssertEqual(AetherSlider<Double>.snapped(0.537, lower: 0.5, upper: 2, step: 0.05), 0.55, accuracy: 0.0001)
        XCTAssertEqual(AetherSlider<Double>.snapped(5, lower: 0.5, upper: 2, step: 0.05), 2)
        XCTAssertEqual(AetherSlider<Double>.snapped(-1, lower: 0, upper: 1, step: nil), 0)
    }

    // MARK: Displays

    func testOneVideoSpansTwoDisplaysSideBySide() {
        let screens: [(id: String, frame: CGRect)] = [
            ("left", CGRect(x: 0, y: 0, width: 1600, height: 900)),
            ("right", CGRect(x: 1600, y: 0, width: 1600, height: 900))
        ]
        let frames = SpanLayout.videoFrames(videoSize: CGSize(width: 3840, height: 1080), screens: screens)
        let left = try? XCTUnwrap(frames["left"])
        let right = try? XCTUnwrap(frames["right"])
        // The video fills 3200×900 (it is wider, so it is scaled to the height and centred).
        XCTAssertEqual(left?.height ?? 0, 900, accuracy: 0.5)
        XCTAssertEqual((right?.minX ?? 0) - (left?.minX ?? 0), -1600, accuracy: 0.5,
                       "the right display shows the same video moved one screen to the left")
        XCTAssertTrue(SpanLayout.videoFrames(videoSize: CGSize(width: 16, height: 9), screens: [screens[0]]).isEmpty,
                      "one display has nothing to span")
    }

    func testFullScreenWindowsCountOnlyForTheirOwnDisplay() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        XCTAssertTrue(SystemStateMonitor.isFullScreen(CGRect(x: 0, y: 0, width: 1512, height: 982), on: screen))
        XCTAssertFalse(SystemStateMonitor.isFullScreen(CGRect(x: 0, y: 25, width: 1512, height: 900), on: screen),
                       "a large window with the menu bar visible isn't full screen")
        XCTAssertFalse(SystemStateMonitor.isFullScreen(CGRect(x: 1512, y: 0, width: 2560, height: 1440), on: screen))
        XCTAssertTrue(SystemStateMonitor.isCoveringLayer(0))
        XCTAssertTrue(SystemStateMonitor.isCoveringLayer(Int(CGShieldingWindowLevel())), "games drawing above everything count")
        XCTAssertFalse(SystemStateMonitor.isCoveringLayer(25), "the menu bar and Dock never count")
    }

    func testIntroPlaysOnlyWhenAetherStartsAtLogin() {
        XCTAssertTrue(WallpaperEngine.isLoginLaunch(uptime: 90, launchAtLoginEnabled: true))
        XCTAssertFalse(WallpaperEngine.isLoginLaunch(uptime: 90, launchAtLoginEnabled: false))
        XCTAssertFalse(WallpaperEngine.isLoginLaunch(uptime: 7200, launchAtLoginEnabled: true),
                       "opening Aether later in the day doesn't replay the intro")
    }

    // MARK: Wallpaper Engine import

    func testWallpaperEngineVideosImportAndCodeIsSkipped() {
        let folder = URL(fileURLWithPath: "/tmp/we/123")
        let video = Data(#"{"type":"Video","file":"rain.mp4","title":"Rainy Street"}"#.utf8)
        XCTAssertEqual(WallpaperEngineImport.videoItem(projectJSON: video, in: folder),
                       WallpaperEngineImport.Item(url: folder.appendingPathComponent("rain.mp4"), title: "Rainy Street"))
        let scene = Data(#"{"type":"scene","file":"scene.json","title":"Cat"}"#.utf8)
        XCTAssertNil(WallpaperEngineImport.videoItem(projectJSON: scene, in: folder))
        let web = Data(#"{"type":"web","file":"index.html"}"#.utf8)
        XCTAssertNil(WallpaperEngineImport.videoItem(projectJSON: web, in: folder))
        let escape = Data(#"{"type":"video","file":"../../secret.mp4"}"#.utf8)
        XCTAssertNil(WallpaperEngineImport.videoItem(projectJSON: escape, in: folder), "files outside the item's folder are refused")
    }

    func testWallpaperEngineFolderScanCountsSkippedItems() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let videoFolder = root.appendingPathComponent("1")
        let sceneFolder = root.appendingPathComponent("2")
        try FileManager.default.createDirectory(at: videoFolder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sceneFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(#"{"type":"video","file":"loop.mp4","title":"Loop"}"#.utf8).write(to: videoFolder.appendingPathComponent("project.json"))
        try Data([0]).write(to: videoFolder.appendingPathComponent("loop.mp4"))
        try Data(#"{"type":"scene","file":"scene.json"}"#.utf8).write(to: sceneFolder.appendingPathComponent("project.json"))
        let scan = WallpaperEngineImport.scan(folder: root)
        XCTAssertEqual(scan.items.map(\.title), ["Loop"])
        XCTAssertEqual(scan.skipped, 1)
    }

    // MARK: Screen shapes

    func testFocusPointIsOptionalInCatalogs() throws {
        var wallpaper = Wallpaper.samples[0]
        XCTAssertNil(wallpaper.focusPoint)
        wallpaper.focusPoint = CropPosition(x: 0.3, y: 0.6)
        let decoded = try JSONDecoder().decode(Wallpaper.self, from: JSONEncoder().encode(wallpaper))
        XCTAssertEqual(decoded.focusPoint, CropPosition(x: 0.3, y: 0.6))
    }

    func testPreviewTextureKeepsRedRed() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("No Metal device") }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Aether-063-red-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("red.png")
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 32, bitsPerSample: 8,
                                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(srgbRed: 0.9, green: 0.3, blue: 0.1, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 64, height: 32).fill()
        NSGraphicsContext.restoreGraphicsState()
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
        let small = try XCTUnwrap(PreviewImageCache.downsample(url: url, maxPixel: 32))
        let texture = try XCTUnwrap(PreviewTexture.rgba(from: small, device: device))
        XCTAssertEqual(texture.pixelFormat, .rgba8Unorm)
        var pixel = [UInt8](repeating: 0, count: 4)
        texture.getBytes(&pixel, bytesPerRow: texture.width * 4, from: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0)
        XCTAssertGreaterThan(pixel[0], pixel[2], "red must stay in the red channel, not swap with blue")
    }
}
