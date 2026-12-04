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
