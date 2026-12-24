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
        .panelFrame(width: 560, height: 560)
        .background(AetherBackground(palette: [.indigo, .purple, .orange], drifts: false))
        .tint(AetherTheme.violet)
    }
}

enum WhatsNew {
    struct Item: Identifiable { let id = UUID(); let symbol: String; let title: String; let detail: String }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.67.0"
    }

    static let lastSeenKey = "Aether.LastSeenVersion"

    /// Shown when someone who finished onboarding opens a version they have not seen yet
    /// (people updating from 0.55 or earlier have no stored version and see it once).
    /// New installs record the version when onboarding finishes, so they never see it.
    static func shouldShow(lastSeen: String, current: String, completedOnboarding: Bool) -> Bool {
        completedOnboarding && lastSeen != current
    }

    static let highlights: [Item] = [
        Item(symbol: "waveform", title: String(localized: "Effects that move with your music"),
             detail: String(localized: "Wallpapers can move with the sound your Mac plays, from music to games. Turn it on in Settings → Playback. Nothing is recorded.")),
        Item(symbol: "paintpalette", title: String(localized: "Your colors"),
             detail: String(localized: "Give any wallpaper another look in its Effects tab, or set brightness, contrast, saturation, warmth and hue yourself.")),
        Item(symbol: "drop", title: String(localized: "Click the water"),
             detail: String(localized: "A click on the empty desktop sends water rings across wallpapers with effects.")),
        Item(symbol: "app.badge", title: String(localized: "Rules for Apps"),
             detail: String(localized: "Aether pauses, or shows another wallpaper, while an app you choose is open. Set it up on the Playlists page.")),
        Item(symbol: "rectangle.on.rectangle", title: String(localized: "Saved Setups"),
             detail: String(localized: "Save what all your displays show, and bring it back with one click from the Playlists page or the menu bar.")),
        Item(symbol: "checkmark.seal", title: String(localized: "Support This Art goes further"),
             detail: String(localized: "Aether wallpapers now have the watermark inside the picture. When you’ve bought Support This Art, Aether gets each wallpaper without it from its own server, so artists’ originals are no longer public.")),
        Item(symbol: "scroll", title: String(localized: "Smoother scrolling"),
             detail: String(localized: "The gallery scrolls more smoothly, and Help → Measure Performance now shows how smoothly it scrolled on your Mac.")),
        Item(symbol: "arrow.triangle.2.circlepath", title: String(localized: "Updates that look after themselves"),
             detail: String(localized: "After an update, Aether refreshes its desktop widgets, keeps opening at login if you chose that, and carries over your wallpapers, playlists and settings.")),
        Item(symbol: "character.bubble", title: String(localized: "Arabic, right to left"),
             detail: String(localized: "In Arabic, Aether now reads from right to left, and more of the app is translated in every language.")),
        Item(symbol: "folder", title: String(localized: "Import a wallpaper folder"),
             detail: String(localized: "File → Import Wallpaper Folder… adds the wallpapers in a folder, including videos placed straight in it.")),
        Item(symbol: "sparkles", title: String(localized: "Small fixes"),
             detail: String(localized: "A quicker start, less memory for still wallpapers and many small fixes from testing.")),
    ]
}
