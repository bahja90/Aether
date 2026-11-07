import Foundation

/// Layout uses macOS points, not display pixels: Retina scaling must not change breakpoints.
enum AppLayout {
    static let minimumWindowWidth: CGFloat = 820
    static let minimumWindowHeight: CGFloat = 560
    static let minimumBrowserWidth: CGFloat = 520
    static let minimumInspectorWidth: CGFloat = 320
    static let splitDividerWidth: CGFloat = 1
    static let studioSidebarBreakpoint: CGFloat = 900

    static func showsInlineDetails(detailWidth: CGFloat) -> Bool {
        // Leave breathing room beyond the hard minimums when opening a third column.
        detailWidth >= 960
    }

    static func detailsSheetHeight(availableHeight: CGFloat) -> CGFloat {
        min(560, max(280, availableHeight - 48))
    }
}
