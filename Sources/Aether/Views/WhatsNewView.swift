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
                    .aetherLink()
                Spacer()
                Button("Continue", action: dismiss).buttonStyle(RibbonButtonStyle(compact: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 560, height: 560)
        .background(AetherBackground(palette: [.indigo, .purple, .orange], drifts: false))
        .tint(AetherTheme.violet)
    }
}

enum WhatsNew {
    struct Item: Identifiable { let id = UUID(); let symbol: String; let title: String; let detail: String }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.64.10"
    }

    static let lastSeenKey = "Aether.LastSeenVersion"

    /// Shown when someone who finished onboarding opens a version they have not seen yet
    /// (people updating from 0.55 or earlier have no stored version and see it once).
    /// New installs record the version when onboarding finishes, so they never see it.
    static func shouldShow(lastSeen: String, current: String, completedOnboarding: Bool) -> Bool {
        completedOnboarding && lastSeen != current
    }

    static let highlights: [Item] = [
        Item(symbol: "moon.stars", title: String(localized: "A screen saver for each display"),
             detail: String(localized: "Choose a different screen saver for every display on the new Screen Saver page in the sidebar, from your own wallpapers and the ones from the Aether website.")),
        Item(symbol: "power", title: String(localized: "Back right after a restart"),
             detail: String(localized: "When Aether opens at login, your wallpapers, playlists and menu-bar controls return at once, without opening the window.")),
        Item(symbol: "photo", title: String(localized: "A matching login screen"),
             detail: String(localized: "While your Mac restarts, on the lock and login screens and in macOS’s own screen saver, you now see your Aether wallpaper instead of an unrelated picture.")),
        Item(symbol: "cursorarrow.motionlines", title: String(localized: "Effects start at once"),
             detail: String(localized: "Minimise or hide your windows and the pointer trail and depth effect start straight away. The desktop widget keeps its picture when macOS dims widgets.")),
        Item(symbol: "line.3.horizontal.decrease.circle", title: String(localized: "Find the right wallpaper"),
             detail: String(localized: "Filter Discover by mood, size and artist, and browse picks for the season and what’s new this week.")),
        Item(symbol: "chart.bar", title: String(localized: "Popular, by what people keep"),
             detail: String(localized: "Popular now ranks wallpapers by how many people keep them on their desktop for a day, counted only from people who share anonymous usage.")),
        Item(symbol: "text.bubble", title: String(localized: "Clearer words"),
             detail: String(localized: "Plainer messages and settings throughout, with fewer technical terms.")),
    ]
}
