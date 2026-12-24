import AppKit
import SwiftUI

/// Set window appearance directly, without a scene preference propagation cycle.
struct WindowAppearance: NSViewRepresentable {
    let appearance: AppAppearance
    func makeNSView(context: Context) -> AppearanceAnchor { AppearanceAnchor() }
    func updateNSView(_ view: AppearanceAnchor, context: Context) {
        view.desired = appearance
        view.applyAppearance()
    }
}

final class AppearanceAnchor: NSView {
    var desired: AppAppearance = .system
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyAppearance()
    }
    /// Applies the choice to the whole app (every window, Settings, sheets and menus), and
    /// clears any per-window override so windows simply inherit it. Setting a single window
    /// asynchronously, as before, left some windows and SwiftUI's colour scheme out of step.
    func applyAppearance() {
        let target: NSAppearance?
        switch desired {
        case .system: target = nil
        case .light: target = NSAppearance(named: .aqua)
        case .dark: target = NSAppearance(named: .darkAqua)
        }
        if NSApp.appearance?.name != target?.name { NSApp.appearance = target }
        for window in NSApp.windows where window.appearance != nil { window.appearance = nil }
    }
}

/// Hides the title text in the window's title bar. Pages show their own large title, so the
/// title bar repeating it ("Scenes" twice) was redundant (0.62). The window keeps its title for
/// the Window menu, Mission Control and VoiceOver.
struct HiddenWindowTitle: NSViewRepresentable {
    func makeNSView(context: Context) -> TitleHidingView { TitleHidingView() }
    func updateNSView(_ view: TitleHidingView, context: Context) { view.hideTitle() }
}

final class TitleHidingView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        hideTitle()
    }
    func hideTitle() { window?.titleVisibility = .hidden }
}

private struct VisibleScreenHeightKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }

extension EnvironmentValues {
    /// Stands in for the height between the menu bar and the Dock, so tests can lay a panel out
    /// for a screen that isn't connected. Nil (always, in the running app) means the real screen.
    var visibleScreenHeight: CGFloat? {
        get { self[VisibleScreenHeightKey.self] }
        set { self[VisibleScreenHeightKey.self] = newValue }
    }
}

/// Gives its content the height available for a panel on the screen in use, and again when the
/// display, its resolution or the Dock changes.
@MainActor
private struct PanelHeightReader: ViewModifier {
    enum Use {
        /// A panel of this size, shorter where the screen is.
        case panel(width: CGFloat, height: CGFloat)
        /// Fields as tall as they need to be, scrolling past what is left beside `reserved`.
        case fields(reserved: CGFloat)
    }
    let use: Use
    let chrome: CGFloat
    @Environment(\.visibleScreenHeight) private var testHeight
    @State private var screenHeight = PanelHeightReader.currentScreenHeight()

    /// `NSScreen.main` is the screen of the window in use.
    private static func currentScreenHeight() -> CGFloat { NSScreen.main?.visibleFrame.height ?? 800 }

    private func height(_ ideal: CGFloat) -> CGFloat {
        AppLayout.panelHeight(ideal: ideal, visibleHeight: testHeight ?? screenHeight, chrome: chrome)
    }

    func body(content: Content) -> some View {
        sized(content)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
                screenHeight = Self.currentScreenHeight()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeScreenNotification)) { _ in
                screenHeight = Self.currentScreenHeight()
            }
    }

    @ViewBuilder private func sized(_ content: Content) -> some View {
        switch use {
        case .panel(let width, let ideal):
            content.frame(width: width, height: height(ideal))
        case .fields(let reserved):
            ScrollView { content }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: height(.infinity) - reserved)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension View {
    /// For sheets and fixed-size windows whose content can scroll: use instead of `.frame(width:height:)`.
    @MainActor func panelFrame(width: CGFloat, height: CGFloat, chrome: CGFloat = AppLayout.sheetChrome) -> some View {
        modifier(PanelHeightReader(use: .panel(width: width, height: height), chrome: chrome))
    }

    /// For the fields of a sheet that has no fixed height. `reserved` is what the title, the
    /// buttons and the padding around the fields take, so those always stay on the screen.
    @MainActor func scrollsInShortPanel(reserving reserved: CGFloat, chrome: CGFloat = AppLayout.sheetChrome) -> some View {
        modifier(PanelHeightReader(use: .fields(reserved: reserved), chrome: chrome))
    }
}
