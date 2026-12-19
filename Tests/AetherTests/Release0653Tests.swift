import Combine
import XCTest
@testable import Aether

/// 0.65.3: fixes from the two-display QA pass of 0.65.2 (83) on the owner's Mac, 19 December 2026.
@MainActor
final class Release0653Tests: XCTestCase {
    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: repositoryRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private func display(_ id: String, main: Bool = false, legacy: String? = nil) -> DisplayProfile {
        DisplayProfile(id: id, name: id, pixelWidth: 2560, pixelHeight: 1440, scaleFactor: 1, isMain: main, legacyID: legacy)
    }

    private func assignment(_ displayID: String) -> DisplayAssignment {
        DisplayAssignment(displayID: displayID, wallpaperID: UUID(), scalingMode: .fill, playbackRate: 1)
    }

    /// Closing the lid: whoever reacts to a display change must see the new screens, not the old ones.
    func testDisplayChangeIsAnnouncedAfterTheNewListIsStored() {
        let manager = DisplayManager()
        let laptop = display("laptop", main: true), monitor = display("monitor")
        manager.update([laptop, monitor])
        var seen: [[String]] = []
        let subscription = manager.displaysChanged.sink { _ in seen.append(manager.displays.map(\.id)) }
        manager.update([monitor])            // lid closed
        manager.update([monitor])            // no change: no announcement
        manager.update([laptop, monitor])    // lid opened
        subscription.cancel()
        XCTAssertEqual(seen, [["monitor"], ["laptop", "monitor"]])
    }

    func testTheEngineReconcilesFromTheAnnouncementNotThePublishedValue() throws {
        let services = try source("Sources/Aether/App/AppServices.swift")
        XCTAssertTrue(services.contains("displays.displaysChanged"))
        XCTAssertFalse(services.contains("displays.$displays"), "$displays fires before the list is stored")
    }

    func testOnlyConnectedDisplaysCountAsRunning() {
        let laptop = display("laptop", main: true), monitor = display("monitor", legacy: "2")
        let saved = ["laptop": assignment("laptop"), "2": assignment("2"), "old-tv": assignment("old-tv")]
        XCTAssertEqual(WallpaperEngine.connectedAssignments(saved, on: [laptop, monitor]).count, 2)
        XCTAssertEqual(WallpaperEngine.connectedAssignments(saved, on: [monitor]).map(\.displayID), ["2"])
        XCTAssertTrue(WallpaperEngine.connectedAssignments(saved, on: []).isEmpty)
        for path in ["Sources/Aether/Views/ContentView.swift", "Sources/Aether/Views/PlaybackStatusView.swift",
                     "Sources/Aether/Services/PerformanceCheck.swift"] {
            let text = try? source(path)
            XCTAssertFalse(text?.contains("engine.assignments.count") ?? true, path)
            XCTAssertTrue(text?.contains("connectedAssignments(on:") ?? false, path)
        }
    }

    /// Dimmed desktop widgets (an app in front) kept a grey card: the picture must be a background
    /// macOS keeps, in full colour.
    func testWidgetPictureSurvivesTheDimmedStyle() throws {
        let widget = try source("Extensions/AetherWidgets/AetherWidgets.swift")
        XCTAssertTrue(widget.contains(".containerBackgroundRemovable(false)"))
        XCTAssertTrue(widget.contains("widgetAccentedRenderingMode(.fullColor)"))
        XCTAssertTrue(widget.contains("#available(macOS 15.0, *)"), "the deployment target is macOS 14")
        XCTAssertTrue(widget.contains(".containerBackground(for: .widget) { background }"))
    }

    func testPickerTilesKeepTheirPressActionForVoiceOver() throws {
        let grid = try source("Sources/Aether/Views/WallpaperPickerGrid.swift")
        XCTAssertTrue(grid.contains(".accessibilityElement(children: .ignore)"))
        XCTAssertTrue(grid.contains(".accessibilityAction(.default, toggle)"))
    }
}
