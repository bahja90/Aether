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
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.63.5"
    }

    static let lastSeenKey = "Aether.LastSeenVersion"

    /// Shown when someone who finished onboarding opens a version they have not seen yet
    /// (people updating from 0.55 or earlier have no stored version and see it once).
    /// New installs record the version when onboarding finishes, so they never see it.
    static func shouldShow(lastSeen: String, current: String, completedOnboarding: Bool) -> Bool {
        completedOnboarding && lastSeen != current
    }

    static let highlights: [Item] = [
        Item(symbol: "play.rectangle.on.rectangle", title: String(localized: "Automation is now Playlists"),
             detail: String(localized: "A clearer name and a new look: pick wallpapers by their pictures, then add, remove or reorder them any time. When you choose a wallpaper yourself, the playlist pauses on that display until you resume it.")),
        Item(symbol: "hare", title: String(localized: "Smoother and lighter"),
             detail: String(localized: "Galleries scroll smoothly, pictures load at the size they are shown, and Aether uses less memory.")),
        Item(symbol: "rectangle.split.3x1", title: String(localized: "Videos across all your displays"),
             detail: String(localized: "Spread one video over every display, or let a display copy another and follow its changes.")),
        Item(symbol: "sunrise", title: String(localized: "An intro at login"),
             detail: String(localized: "Choose a video that plays once when Aether starts at login, then your wallpapers return.")),
        Item(symbol: "sparkles.tv", title: String(localized: "HDR video"),
             detail: String(localized: "HDR wallpapers keep their bright highlights on displays that support it.")),
        Item(symbol: "paintbrush.pointed", title: String(localized: "Studio for artists"),
             detail: String(localized: "Paint where each effect shows, offer people your own named sliders, and share Scenes with a short preview clip.")),
        Item(symbol: "waveform", title: String(localized: "Sound visualiser and your next event"),
             detail: String(localized: "Bars that move with music from the microphone, and your next calendar event under the clock if you turn it on.")),
        Item(symbol: "square.and.arrow.down.on.square", title: String(localized: "Moving from Windows?"),
             detail: String(localized: "File → Import from Wallpaper Engine brings in your video wallpapers with their names.")),
    ]
}
