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
                    Text("Your wallpapers come alive. Here are the highlights.").foregroundStyle(.secondary)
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
                Link("Full release notes", destination: AetherLinks.releaseNotes(for: WhatsNew.currentVersion))
                Spacer()
                Button("Continue", action: dismiss).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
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
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.61"
    }

    static let lastSeenKey = "Aether.LastSeenVersion"

    /// Shown when someone who finished onboarding opens a version they have not seen yet
    /// (people updating from 0.55 or earlier have no stored version and see it once).
    /// New installs record the version when onboarding finishes, so they never see it.
    static func shouldShow(lastSeen: String, current: String, completedOnboarding: Bool) -> Bool {
        completedOnboarding && lastSeen != current
    }

    static let highlights: [Item] = [
        Item(symbol: "play.rectangle.on.rectangle", title: String(localized: "Effects on videos"),
             detail: String(localized: "The cursor trail, the light that follows the pointer, the clock and effects such as snow now work over video wallpapers too.")),
        Item(symbol: "drop", title: String(localized: "Seven new effects"),
             detail: String(localized: "Water ripple, heat shimmer, gentle sway, lightning, colour pulse, soft bloom and vignette join snow, rain, fireflies and more.")),
        Item(symbol: "clock.badge", title: String(localized: "Clocks your way"),
             detail: String(localized: "Colours and gradients, a greeting, presets, a position for each display, and a clock just for one wallpaper.")),
        Item(symbol: "sun.and.horizon", title: String(localized: "Dawn, day, dusk and night"),
             detail: String(localized: "Wallpapers that follow the time of day, and a wallpaper for each Focus in System Settings → Focus.")),
        Item(symbol: "moon.stars", title: String(localized: "Screen saver mode and smooth changes"),
             detail: String(localized: "Your wallpaper fills the screen when the Mac is idle. Wallpapers fade, dissolve or slide when they change, and pause while windows cover them.")),
        Item(symbol: "eye", title: String(localized: "Quick Look and faster browsing"),
             detail: String(localized: "Press Space to see a wallpaper full size, use the arrow keys, drag a card onto a display, search by colour and select several at once.")),
        Item(symbol: "paintbrush.pointed", title: String(localized: "Studio and scenes"),
             detail: String(localized: "Give your own pictures and videos effects and a clock design, then export them as a scene anyone with Aether can open.")),
        Item(symbol: "icloud", title: String(localized: "Widgets, iCloud and backups"),
             detail: String(localized: "A Now Showing widget with Next and Pause, optional iCloud sync, backup and restore, and Help → Report a Problem.")),
    ]
}
