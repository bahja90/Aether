import AppKit
import XCTest
@testable import Aether

/// 0.64.14: the Dock icon opens the main window after Aether started at login with no window.
@MainActor
final class Release06414Tests: XCTestCase {
    func testOnlyTheMainWindowGroupCountsAsTheMainWindow() {
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 200, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.identifier = NSUserInterfaceItemIdentifier("aether-main-AppWindow-1")
        XCTAssertTrue(MainWindowCoordinator.isMainWindow(window))
        window.identifier = NSUserInterfaceItemIdentifier("report-problem")
        XCTAssertFalse(MainWindowCoordinator.isMainWindow(window))
        window.identifier = nil
        XCTAssertFalse(MainWindowCoordinator.isMainWindow(window))
    }
}
