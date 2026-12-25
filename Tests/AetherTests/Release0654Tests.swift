import AppKit
import XCTest
@testable import Aether

/// 0.65.4: Next feels instant. Every screen that shows a wallpaper changes in the same moment,
/// what Next will show is decoded ahead of time, and the widget changes together with the desktop.
@MainActor
final class Release0654Tests: XCTestCase {
    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: repositoryRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private func display(_ id: String, main: Bool = false) -> DisplayProfile {
        DisplayProfile(id: id, name: id, pixelWidth: 2560, pixelHeight: 1440, scaleFactor: 1, isMain: main, legacyID: nil)
    }

    private func wallpaper(_ title: String, favorite: Bool = false) -> Wallpaper {
        var item = Wallpaper(title: title, collection: "Test", category: .nature, kind: .staticImage,
                             sourceURL: URL(fileURLWithPath: "/tmp/\(title).png"),
                             palette: .init(primary: "000000", secondary: "000000", accent: "FFFFFF"), variants: [])
        item.isFavorite = favorite
        return item
    }

    private func showing(_ item: Wallpaper, on displayID: String, mode: WallpaperScalingMode = .fill) -> DisplayAssignment {
        DisplayAssignment(displayID: displayID, wallpaperID: item.id, scalingMode: mode, playbackRate: 1)
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    private func writePNG(width: Int, height: Int, to url: URL) throws {
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
    }

    // MARK: Every screen changes

    func testNextChangesEveryDisplayThatShowsAWallpaper() {
        let laptop = display("laptop", main: true), monitor = display("monitor")
        let a = wallpaper("a"), b = wallpaper("b"), c = wallpaper("c")
        let assignments = ["laptop": showing(a, on: "laptop"), "monitor": showing(b, on: "monitor", mode: .fit)]
        let targets = AutomationManager.displaysShowing([laptop, monitor], assignments: assignments)
        XCTAssertEqual(targets.map(\.id), ["laptop", "monitor"])
        let steps = AutomationManager.cycleSteps(for: targets, assignments: assignments, wallpapers: [a, b, c])
        XCTAssertEqual(steps.map(\.display.id), ["laptop", "monitor"])
        XCTAssertEqual(steps.map(\.wallpaper.title), ["b", "c"], "each display moves on from its own wallpaper")
        XCTAssertEqual(steps.map(\.scalingMode), [.fill, .fit], "each display keeps its own scaling")
    }

    func testTheSameWallpaperOnBothScreensStaysTheSame() {
        let laptop = display("laptop", main: true), monitor = display("monitor")
        let a = wallpaper("a"), b = wallpaper("b")
        let assignments = ["laptop": showing(a, on: "laptop"), "monitor": showing(a, on: "monitor")]
        let steps = AutomationManager.cycleSteps(for: [laptop, monitor], assignments: assignments, wallpapers: [a, b])
        XCTAssertEqual(steps.map(\.wallpaper.title), ["b", "b"])
    }

    func testOnlyDisplaysShowingAWallpaperChange() {
        let laptop = display("laptop", main: true), monitor = display("monitor")
        let a = wallpaper("a")
        XCTAssertEqual(AutomationManager.displaysShowing([laptop, monitor], assignments: ["monitor": showing(a, on: "monitor")])
            .map(\.id), ["monitor"])
        XCTAssertEqual(AutomationManager.displaysShowing([laptop, monitor], assignments: [:]).map(\.id), ["laptop"],
                       "with nothing showing, Next starts on the first display")
    }

    func testFavoritesStillLeadTheCycle() {
        let laptop = display("laptop", main: true)
        let a = wallpaper("a", favorite: true), b = wallpaper("b"), c = wallpaper("c", favorite: true)
        let steps = AutomationManager.cycleSteps(for: [laptop], assignments: ["laptop": showing(a, on: "laptop")],
                                                 wallpapers: [a, b, c])
        XCTAssertEqual(steps.map(\.wallpaper.title), ["c"])
    }

    func testNextAndPreviousRunTogether() throws {
        let automation = try source("Sources/Aether/Services/AutomationManager.swift")
        XCTAssertEqual(automation.components(separatedBy: "engine.together {").count - 1, 2, "Next and Previous")
        XCTAssertTrue(automation.contains("engine.applySpanned(steps[0].wallpaper"), "a panorama stays a panorama")
        let engine = try source("Sources/Aether/Services/WallpaperEngine.swift")
        XCTAssertTrue(engine.contains("show(on: display.id)"), "each display's change waits for the others")
        XCTAssertTrue(engine.contains("isShowingBatch = true\n        ordered.forEach { $0.show() }"), "one turn of the run loop")
        XCTAssertTrue(engine.contains("guard !isShowingBatch else { return }"), "the widget is told once")
        XCTAssertLessThanOrEqual(WallpaperEngine.batchWait, 2)
    }

    // MARK: Decoded ahead of time

    func testUpcomingPictureIsDecodedAheadAtTheDisplaySize() async throws {
        let file = try temporaryFolder().appendingPathComponent("wide.png")
        try writePNG(width: 800, height: 400, to: file)
        let prepared = PreparedWallpapers()
        let key = PreparedWallpapers.Key(url: file, pixels: 200, start: 0)
        prepared.prepare([(key, false)])
        for _ in 0..<100 where prepared.image(for: key) == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        let image = try XCTUnwrap(prepared.image(for: key))
        XCTAssertEqual(max(image.width, image.height), 200)
        prepared.prepare([])
        XCTAssertNil(prepared.image(for: key), "only what Next would show is kept")
    }

    func testPreparedPicturesAreCappedAndUsedByTheDesktop() throws {
        let urls = (0..<6).map { URL(fileURLWithPath: "/tmp/missing-\($0).png") }
        let prepared = PreparedWallpapers()
        prepared.prepare(urls.map { (PreparedWallpapers.Key(url: $0, pixels: 100, start: 0), false) })
        XCTAssertEqual(PreparedWallpapers.limit, 4)
        let engine = try source("Sources/Aether/Services/WallpaperEngine.swift")
        XCTAssertTrue(engine.contains("prepared: preparedPicture"), "scenes use the prepared picture")
        XCTAssertTrue(engine.contains("preparedPicture.map(PreviewImageCache.makeImage)"), "stills use it")
        XCTAssertTrue(engine.contains("video.holdPreparedPoster(look.flatMap"), "videos show their first frame at once")
        XCTAssertTrue(engine.contains("video.isReadyForDisplay || video.hasPreparedPoster"))
        XCTAssertTrue(engine.contains("video.showPreparedPosterIfNeeded()\n                            self.finishApply("),
                      "the first frame appears with the change, not before it")
        let services = try source("Sources/Aether/App/AppServices.swift")
        XCTAssertTrue(services.contains("automation.prepareUpcoming(library: library, engine: engine, displayManager: displays)"))
    }

    // MARK: The widget changes together with the desktop

    func testWidgetPictureIsWrittenWholeAndBeforeTheTitle() throws {
        let folder = try temporaryFolder()
        let file = folder.appendingPathComponent("now-showing.jpg")
        try writePNG(width: 64, height: 64, to: folder.appendingPathComponent("in.png"))
        let image = try XCTUnwrap(WidgetBridge.imageThumbnail(folder.appendingPathComponent("in.png")))
        WidgetBridge.writeAtomically(image, to: file)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path + ".partial"))
        let bridge = try source("Sources/Aether/Services/WidgetBridge.swift")
        let picture = try XCTUnwrap(bridge.range(of: "if !useReadyThumbnail(for: wallpaper)"))
        let title = try XCTUnwrap(bridge.range(of: "WidgetSnapshot(title: wallpaper?.title"))
        XCTAssertLessThan(picture.lowerBound, title.lowerBound)
        XCTAssertEqual(WidgetBridge.upcomingName(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!),
                       "upcoming-00000000-0000-0000-0000-000000000001.jpg")
    }

    func testWidgetButtonsWaitForAether() throws {
        let widget = try source("Extensions/AetherWidgets/AetherWidgets.swift")
        XCTAssertTrue(widget.contains("await WidgetShared.postAndWait(\"com.bahja90.aether.widget.next\")"))
        XCTAssertTrue(widget.contains("await WidgetShared.postAndWait(\"com.bahja90.aether.widget.pause\")"))
        XCTAssertTrue(widget.contains("timeout: TimeInterval = 1.5"))
    }
}
