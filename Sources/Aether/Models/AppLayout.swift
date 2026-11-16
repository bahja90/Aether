import Foundation

/// Layout uses macOS points, not display pixels: Retina scaling must not change breakpoints.
enum AppLayout {
    static let minimumWindowWidth: CGFloat = 820
    static let minimumWindowHeight: CGFloat = 560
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

    static func detailsSheetHeight(availableHeight: CGFloat) -> CGFloat {
        min(560, max(280, availableHeight - 48))
    }
}

