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
    func applyAppearance() {
        let requested: NSAppearance.Name?
        switch desired { case .system: requested = nil; case .light: requested = .aqua; case .dark: requested = .darkAqua }
        guard let window, window.appearance?.name != requested else { return }
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window else { return }
            let name: NSAppearance.Name?
            switch self.desired { case .system: name = nil; case .light: name = .aqua; case .dark: name = .darkAqua }
            if window.appearance?.name != name { window.appearance = name.flatMap { NSAppearance(named: $0) } }
        }
    }
}
