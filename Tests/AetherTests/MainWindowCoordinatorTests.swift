import AppKit
import XCTest
@testable import Aether

final class MainWindowCoordinatorTests: XCTestCase {
    @MainActor
    func testHiddenWindowIsReusedWithoutCreatingAnother() {
        _ = NSApplication.shared
        let coordinator = MainWindowCoordinator()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        var creations = 0
        coordinator.register(window) { creations += 1 }
        window.orderOut(nil)
        XCTAssertTrue(coordinator.show())
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(creations, 0)
    }

    @MainActor
    func testClosedWindowRequestsNewScene() async {
        _ = NSApplication.shared
        let coordinator = MainWindowCoordinator()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let creation = expectation(description: "A closed main window requests a replacement scene")
        coordinator.register(window) { creation.fulfill() }
        window.close()
        XCTAssertTrue(coordinator.show())
        await fulfillment(of: [creation], timeout: 2)
    }
}
