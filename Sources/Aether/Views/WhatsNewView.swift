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
                            Image(systemName: item.symbol).font(.title3).foregroundStyle(AetherTheme.ribbon).frame(width: 28)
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
                Link("Full release notes", destination: AetherLinks.releaseNotes(for: WhatsNew.currentVersion))
                Spacer()
                Button("Continue", action: dismiss).buttonStyle(RibbonButtonStyle(compact: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 560, height: 560)
        .background(AetherBackground(palette: [.indigo, .purple, .orange], drifts: false))
    }
}

enum WhatsNew {
    struct Item: Identifiable { let id = UUID(); let symbol: String; let title: String; let detail: String }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.62"
    }

    static let lastSeenKey = "Aether.LastSeenVersion"

    /// Shown when someone who finished onboarding opens a version they have not seen yet
    /// (people updating from 0.55 or earlier have no stored version and see it once).
    /// New installs record the version when onboarding finishes, so they never see it.
    static func shouldShow(lastSeen: String, current: String, completedOnboarding: Bool) -> Bool {
        completedOnboarding && lastSeen != current
    }

    static let highlights: [Item] = [
        Item(symbol: "sparkles", title: String(localized: "Effects show instantly"),
             detail: String(localized: "Add or change an effect, the clock or depth, and your desktop updates straight away.")),
        Item(symbol: "clock", title: String(localized: "One clock, in one place"),
             detail: String(localized: "Set up the clock in any wallpaper’s Effects tab. It stays the same on every wallpaper, and Scenes can bring the artist’s design.")),
        Item(symbol: "gearshape", title: String(localized: "A new Settings window"),
             detail: String(localized: "Settings now looks like the rest of Aether, with a sidebar and everything about playback in one place.")),
        Item(symbol: "calendar.badge.clock", title: String(localized: "Automation, redesigned"),
             detail: String(localized: "See your day on a timeline and drag to change times. Open a playlist to reorder, remove or add wallpapers.")),
        Item(symbol: "line.3.horizontal.decrease.circle", title: String(localized: "Easier browsing"),
             detail: String(localized: "Arrows show when there are more filters, sorting sits next to them with a new Popular order, and Shift-click selects several wallpapers.")),
        Item(symbol: "4k.tv", title: String(localized: "Maximum quality by default"),
             detail: String(localized: "Wallpapers play at full quality unless you choose otherwise in Settings → Playback.")),
    ]
}
