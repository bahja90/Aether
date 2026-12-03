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
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.60"
    }

    static let lastSeenKey = "Aether.LastSeenVersion"

    /// Shown when someone who finished onboarding opens a version they have not seen yet
    /// (people updating from 0.55 or earlier have no stored version and see it once).
    /// New installs record the version when onboarding finishes, so they never see it.
    static func shouldShow(lastSeen: String, current: String, completedOnboarding: Bool) -> Bool {
        completedOnboarding && lastSeen != current
    }

    static let highlights: [Item] = [
        Item(symbol: "paintpalette", title: String(localized: "A new look"),
             detail: String(localized: "The window glows in your wallpaper's colours, your displays sit in the sidebar, and filters, details and effects are one click away.")),
        Item(symbol: "snowflake", title: String(localized: "Snow, rain, fireflies and more"),
             detail: String(localized: "Add snow, rain, floating dust, fireflies or light rays to any still wallpaper in its Effects tab, and turn on a soft light that follows your pointer.")),
        Item(symbol: "cube.transparent", title: String(localized: "3D depth"),
             detail: String(localized: "Still wallpapers now have depth. Aether works out what is near and far on your Mac, and the scene tilts gently as you move the pointer.")),
        Item(symbol: "sparkles", title: String(localized: "A glowing cursor trail"),
             detail: String(localized: "A soft ribbon of light with sparks follows the pointer over the desktop. Choose Aurora, Ember, Frost or Moonlight.")),
        Item(symbol: "clock", title: String(localized: "A clock on your wallpaper"),
             detail: String(localized: "Four clock styles that follow your language and 12/24-hour setting. With depth, a character in front can overlap the clock.")),
        Item(symbol: "slider.horizontal.3", title: String(localized: "Your choice"),
             detail: String(localized: "Turn each effect on or off in a wallpaper's Effects tab, or for everything in Settings → Effects.")),
    ]
}
