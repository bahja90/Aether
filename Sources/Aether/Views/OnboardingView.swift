import SwiftUI
import AppKit

struct OnboardingView: View {
    let complete: () -> Void
    let beginImport: () -> Void
    @State private var page = 0

    private let pages: [(String, String, String)] = [
        ("sparkles", "Welcome to Aether Engine", "Choose a wallpaper in Discover, download it, then press Play to apply it. You can also import your own image or video."),
        ("display.2", "Designed for every display", "Aether Engine detects Retina, 4K, 5K, 6K, and ultrawide displays and remembers each assignment."),
        ("leaf", "Power-aware by design", "Animation can pause on battery, in Low Power Mode, or while another app is full screen."),
        ("heart", "Support this art", "Catalog wallpapers are free with an Aether Engine watermark. Support This Art removes it with a one-time purchase. No subscription. Restore Purchases is available in the footer and Settings. Personal imports are watermark-free."),
        ("dock.rectangle", "Ready when you are", "Close the window to keep wallpapers running. Click Aether Engine in the Dock to return. Quit Aether Engine to stop the app.")
    ]

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            if page == 0 {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().scaledToFit().frame(width: 96, height: 96)
                    .accessibilityLabel("Aether Engine")
            } else {
                Image(systemName: pages[page].0)
                .font(.system(size: 58, weight: .light))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.purple)
            }
            Text(pages[page].1).font(.largeTitle.bold())
            Text(pages[page].2)
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
            Spacer()
            HStack {
                ForEach(pages.indices, id: \.self) { index in
                    Circle()
                        .fill(index == page ? Color.primary : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
            }
            HStack {
                if page > 0 { Button("Back") { page -= 1 } }
                if page < pages.count - 1 { Button("Skip") { complete() }.buttonStyle(.plain) }
                Spacer()
                if page == pages.count - 1 { Button("Import Files…") { beginImport() } }
                Button(page == pages.count - 1 ? "Explore Wallpapers" : "Continue") {
                    if page == pages.count - 1 { complete() } else { page += 1 }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(36)
        .frame(width: 660, height: 500)
        .interactiveDismissDisabled()
    }
}

