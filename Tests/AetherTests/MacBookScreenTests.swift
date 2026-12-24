import AppKit
import SwiftUI
import XCTest
@testable import Aether

/// Aether on every MacBook screen, from 960 × 600 points ("Larger Text" and smaller) to "More Space".
final class MacBookScreenTests: XCTestCase {
    @MainActor
    func testSmallestMainWindowFitsEveryMacBookScreen() {
        for screen in LayoutCaptureRunner.macBookScreens {
            XCTAssertLessThanOrEqual(AppLayout.minimumWindowWidth, screen.width)
            XCTAssertLessThanOrEqual(AppLayout.minimumWindowHeight + LayoutCaptureRunner.mainTitleBar,
                                     LayoutCaptureRunner.visibleHeight(of: screen), "\(screen)")
        }
    }

    func testPanelHeightKeepsTheDesignWhereItFits() {
        XCTAssertEqual(AppLayout.panelHeight(ideal: 680, visibleHeight: 836), 680)
        XCTAssertEqual(AppLayout.panelHeight(ideal: 680, visibleHeight: 520), 520 - AppLayout.sheetChrome)
        XCTAssertEqual(AppLayout.panelHeight(ideal: 680, visibleHeight: 200), AppLayout.minimumPanelHeight)
        XCTAssertEqual(AppLayout.panelHeight(ideal: 300, visibleHeight: 200), 300, "never taller than designed")
    }

    /// A long import name made Settings wider than its window: every switch was outside it.
    func testLongNamesStayShortInMenus() {
        XCTAssertEqual(AppLayout.menuTitle("Violet Current"), "Violet Current")
        let long = AppLayout.menuTitle(String(repeating: "a", count: 60) + " end")
        XCTAssertEqual(long.count, 44)
        XCTAssertTrue(long.hasSuffix(" end"))
    }

    func testShortDetailsPanelLeavesRoomForItsTabs() {
        XCTAssertLessThanOrEqual(WallpaperDetailLayout.previewMaxHeight(panelHeight: 450), 140)
        XCTAssertTrue(WallpaperDetailLayout.isShort(panelHeight: 450))
        XCTAssertFalse(WallpaperDetailLayout.isShort(panelHeight: 560))
    }

    /// Before 0.67 the New Playlist, playlist, Time of Day and painting sheets were taller than a
    /// 13-inch MacBook Air screen with "Larger Text", so their buttons were below its edge.
    @MainActor
    func testEverySheetAndWindowFitsEveryMacBookScreen() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = "MacBookScreenTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let automation = AutomationManager(storageDirectory: folder.appendingPathComponent("Automation"))
        automation.createPlaylist(name: "Evening", wallpaperIDs: [UUID()], intervalMinutes: 30, shuffles: false)
        let panels = LayoutCaptureRunner.panels(automation: automation,
            library: WallpaperLibrary(storageDirectory: folder, catalogKeys: InMemoryCatalogKeyStore()),
            preferences: AppPreferences(defaults: defaults), engine: WallpaperEngine(),
            displays: DisplayManager(), system: SystemStateMonitor())
        XCTAssertGreaterThanOrEqual(panels.count, 11)
        for screen in LayoutCaptureRunner.macBookScreens {
            let visible = LayoutCaptureRunner.visibleHeight(of: screen)
            for panel in panels {
                let host = NSHostingView(rootView: panel.view.environment(\.visibleScreenHeight, visible))
                XCTAssertGreaterThan(host.fittingSize.height, 100, panel.name)
                XCTAssertLessThanOrEqual(host.fittingSize.height + panel.titleBar, visible,
                                         "\(panel.name) on \(Int(screen.width)) × \(Int(screen.height))")
            }
        }
    }
}
