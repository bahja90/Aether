import Foundation

/// Layout uses macOS points, not display pixels: Retina scaling must not change breakpoints.
enum AppLayout {
    static let minimumWindowWidth: CGFloat = 820
    /// Low enough for the shortest MacBook screens: a 13-inch MacBook Air set to 960 × 600 points
    /// has about 480 left between the menu bar and the Dock, 52 of them for the title bar.
    static let minimumWindowHeight: CGFloat = 420
    static let minimumBrowserWidth: CGFloat = 520
    static let minimumInspectorWidth: CGFloat = 320
    static let splitDividerWidth: CGFloat = 1
    static let studioSidebarBreakpoint: CGFloat = 900

    static let gallerySpacing: CGFloat = 18

    static func galleryPadding(width: CGFloat) -> CGFloat { width < 650 ? 18 : 28 }

    /// Columns share the available width; their contents never dictate a wider scroll view.
    static func galleryColumnCount(contentWidth: CGFloat) -> Int {
        max(1, Int((max(0, contentWidth) + gallerySpacing) / (230 + gallerySpacing)))
    }

    static func showsInlineDetails(detailWidth: CGFloat) -> Bool {
        // Leave breathing room beyond the hard minimums when opening a third column.
        detailWidth >= 960
    }

    /// What surrounds a panel on the screen: the main window's title bar plus a little room for a
    /// sheet, only the title bar for a window of its own.
    static let sheetChrome: CGFloat = 64
    static let windowChrome: CGFloat = 36
    static let minimumPanelHeight: CGFloat = 340

    /// The height of a sheet or fixed-size window: its design height, or less where the space
    /// between the menu bar and the Dock is shorter, so its buttons are never below the screen.
    static func panelHeight(ideal: CGFloat, visibleHeight: CGFloat, chrome: CGFloat = sheetChrome) -> CGFloat {
        min(ideal, max(minimumPanelHeight, visibleHeight - chrome))
    }

    /// A wallpaper's name in a pop-up menu. A menu that keeps its natural size is as wide as its
    /// longest name, and an import can have a very long one; the middle is shortened.
    static func menuTitle(_ title: String, limit: Int = 44) -> String {
        guard title.count > limit else { return title }
        return title.prefix(limit / 2) + "…" + title.suffix(limit - limit / 2 - 1)
    }

    static func detailsSheetHeight(availableHeight: CGFloat) -> CGFloat {
        min(560, max(280, availableHeight - 48))
    }
}

