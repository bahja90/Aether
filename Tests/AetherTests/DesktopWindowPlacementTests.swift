import AppKit
import XCTest
@testable import Aether

/// Regression: wallpapers were invisible on secondary displays because the desktop
/// window's global frame was passed as a screen-relative content rect.
@MainActor
final class DesktopWindowPlacementTests: XCTestCase {
    func testDesktopWindowLandsExactlyOnTheTargetFrame() {
        // Typical arrangements: a display to the right, one to the left, one above/raised.
        let frames = [
            CGRect(x: 3840, y: 0, width: 3840, height: 2160),
            CGRect(x: -2560, y: 0, width: 2560, height: 1440),
            CGRect(x: 1512, y: 982, width: 3008, height: 1692),
            CGRect(x: 0, y: 0, width: 1512, height: 982)
        ]
        for frame in frames {
            for screen in [nil, NSScreen.main] {
                let window = WallpaperEngine.makeDesktopWindow(frame: frame, screen: screen)
                defer { window.close() }
                XCTAssertEqual(window.frame, frame, "frame \(frame) screen \(screen?.localizedName ?? "nil")")
                XCTAssertTrue(window.ignoresMouseEvents)
                XCTAssertTrue(window.collectionBehavior.contains(.canJoinAllSpaces))
            }
        }
    }

    func testEveryConnectedScreenGetsAWindowOnItsOwnFrame() {
        for screen in NSScreen.screens {
            let window = WallpaperEngine.makeDesktopWindow(frame: screen.frame, screen: screen)
            defer { window.close() }
            XCTAssertEqual(window.frame, screen.frame)
            XCTAssertTrue(screen.frame.contains(CGPoint(x: window.frame.midX, y: window.frame.midY)))
        }
    }
}
