import AppKit
import SwiftUI

/// Shown once after an update (never on a first install, which gets the onboarding instead).
struct WhatsNewView: View {
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text("What’s New in Aether \(WhatsNew.currentVersion)").font(.title2.bold())
                    Text("A bigger update. Here are the highlights.").foregroundStyle(.secondary)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(WhatsNew.highlights) { item in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: item.symbol).font(.title3).foregroundStyle(.tint).frame(width: 28)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title).font(.headline)
                                Text(item.detail).font(.callout).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            HStack {
                Link("Full release notes", destination: AetherLinks.website)
                Spacer()
                Button("Continue", action: dismiss).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 560, height: 560)
        .background(AetherBackground(palette: [.indigo, .purple, .orange]))
    }
}

enum WhatsNew {
    struct Item: Identifiable { let id = UUID(); let symbol: String; let title: String; let detail: String }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.56"
    }

    static let lastSeenKey = "Aether.LastSeenVersion"

    /// Shown when someone who finished onboarding opens a version they have not seen yet
    /// (people updating from 0.55 or earlier have no stored version and see it once).
    /// New installs record the version when onboarding finishes, so they never see it.
    static func shouldShow(lastSeen: String, current: String, completedOnboarding: Bool) -> Bool {
        completedOnboarding && lastSeen != current
    }

    static let highlights: [Item] = [
        Item(symbol: "timer", title: String(localized: "Try before you apply"),
             detail: String(localized: "See any wallpaper on your desktop for 15 seconds, then Keep or Revert. Undo any change with ⌥⌘Z.")),
        Item(symbol: "person.2", title: String(localized: "Community"),
             detail: String(localized: "Wallpapers by independent artists, credited to them, with author pages and a way to submit your own.")),
        Item(symbol: "sun.and.horizon", title: String(localized: "A desktop that follows your day"),
             detail: String(localized: "Different wallpapers for dawn, day, dusk and night, per Focus mode, and optional weather effects.")),
        Item(symbol: "display.2", title: String(localized: "Better on more displays"),
             detail: String(localized: "Spread videos across displays in sync, HDR playback, and smarter pausing when windows cover the desktop.")),
        Item(symbol: "command", title: String(localized: "Shortcuts everywhere"),
             detail: String(localized: "Next, Previous and Pause from any app (⌃⌥⌘→, ⌃⌥⌘←, ⌃⌥⌘P), plus Pause for 1 hour or until tomorrow.")),
        Item(symbol: "arrow.down.circle", title: String(localized: "Downloads that keep going"),
             detail: String(localized: "Download whole categories, pause and resume where you stopped, and tidy storage automatically.")),
        Item(symbol: "icloud", title: String(localized: "Sync with iCloud"),
             detail: String(localized: "Favourites, playlists and display settings follow you to your other Macs.")),
    ]
}
