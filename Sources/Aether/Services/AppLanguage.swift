import AppKit
import SwiftUI

/// The language Aether's own text is shown in, and the layout direction that goes with it.
///
/// #42 (0.65): with Arabic the text was translated but the layout stayed left to right: the
/// sidebar on the left and the filter chips running left to right. The direction now follows
/// the language Aether actually shows, not only what AppKit derives from the main bundle (the
/// SwiftPM preview build keeps its translations in a separate resource bundle).
enum AppLanguage {
    /// Languages Aether is translated into (CFBundleLocalizations).
    static let supported = ["en", "de", "ar", "fr", "es", "tr", "ja"]

    /// The first of the person's preferred languages (System Settings, or Aether's own language
    /// in Language & Region) that Aether has; English otherwise.
    static func current(preferred: [String] = Locale.preferredLanguages) -> String {
        Bundle.preferredLocalizations(from: supported, forPreferences: preferred).first ?? "en"
    }

    static func isRightToLeft(_ language: String) -> Bool {
        Locale.Language(identifier: language).characterDirection == .rightToLeft
    }

    static var layoutDirection: LayoutDirection {
        isRightToLeft(current()) ? .rightToLeft : .leftToRight
    }

    /// Asks AppKit to lay out windows, split views and menus right to left when Aether is shown
    /// in a right-to-left language. Registered (lowest priority) before the first window, so a
    /// person's own setting for these keys still wins.
    static func registerLayoutDirection() {
        guard isRightToLeft(current()) else { return }
        UserDefaults.standard.register(defaults: ["AppleTextDirection": true, "NSForceRightToLeftWritingDirection": true])
    }
}

extension View {
    /// The layout direction of Aether's language; applied to every window's root view.
    func aetherLayoutDirection() -> some View {
        environment(\.layoutDirection, AppLanguage.layoutDirection)
    }
}
