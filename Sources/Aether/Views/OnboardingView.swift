import SwiftUI
import AppKit

/// Three short steps: what Aether is, how it behaves on a Mac, and how purchases work.
struct OnboardingView: View {
    let complete: () -> Void
    let beginImport: () -> Void
    @State private var page = 0
    /// Shown on the last page, off until the person turns it on (a switch that is already on is not
    /// consent), and stored only when that page is finished.
    @State private var countsDownloads = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let pageCount = 3

    var body: some View {
        VStack(spacing: AetherTheme.Spacing.l) {
            Spacer(minLength: 0)
            // On a very short screen the page scrolls; the buttons below it stay in place.
            ViewThatFits(in: .vertical) {
                pageContent
                ScrollView { pageContent.frame(maxWidth: .infinity) }
            }
            .layoutPriority(1)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                               removal: .move(edge: .leading).combined(with: .opacity)))
            .id(page)
            Spacer(minLength: 0)
            pageDots
            controls
        }
        .padding(36)
        .panelFrame(width: 660, height: 520)
        .background(AetherBackground(palette: [.indigo, .purple, .orange], drifts: false))
        .interactiveDismissDisabled()
        .onAppear {
            // "Show Welcome Again": start from the choice made before.
            if let choice = UserDefaults.standard.object(forKey: CommunityStore.countDownloadsKey) as? Bool { countsDownloads = choice }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: page)
    }

    @ViewBuilder private var pageContent: some View {
        switch page {
        case 0: welcome
        case 1: features
        default: support
        }
    }

    private var welcome: some View {
        VStack(spacing: AetherTheme.Spacing.l) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().scaledToFit().frame(width: 104, height: 104)
                .accessibilityHidden(true)
            Text("Welcome to Aether Engine").font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Living wallpapers for every display. Browse Aether’s wallpapers, or bring your own images and videos.")
                .font(.title3).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).frame(maxWidth: 460)
        }
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: AetherTheme.Spacing.l) {
            Text("Made for your Mac").font(.largeTitle.bold())
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            FeatureRow(symbol: "display.2", title: "Every display, its own wallpaper",
                       detail: "Retina, 4K, 5K, 6K, ultrawide and portrait displays are detected, and each assignment is remembered.")
            FeatureRow(symbol: "leaf", title: "Power-aware",
                       detail: "Animation can pause on battery, in Low Power Mode, or while another app is full screen.")
            FeatureRow(symbol: "dock.rectangle", title: "Keeps running in the background",
                       detail: "Close the window and your wallpapers keep playing. Click Aether Engine in the Dock to return; quit it to stop.")
        }
        .frame(maxWidth: 500)
    }

    private var support: some View {
        VStack(spacing: AetherTheme.Spacing.l) {
            Image(systemName: "heart.circle.fill")
                .font(.system(size: 52))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.pink)
                .accessibilityHidden(true)
            Text("Support this art").font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Aether wallpapers are free with an Aether Engine watermark. Support This Art removes it with a one-time purchase. No subscription.")
                .font(.title3).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).frame(maxWidth: 480)
                .fixedSize(horizontal: false, vertical: true)
            Text("Your own imports are always watermark-free. Restore Purchases is in Settings.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).frame(maxWidth: 480)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: AetherTheme.Spacing.s) {
                DownloadCountControl(isOn: $countsDownloads)
                Link("Privacy Policy", destination: AetherLinks.privacyPolicy).aetherLink().font(.caption)
            }
            .padding(14)
            .frame(maxWidth: 480, alignment: .leading)
            .glassPanel(radius: 14)
        }
    }

    /// The last page's buttons: keep the choice made there, then go on.
    private func finish(_ next: () -> Void) {
        CommunityStore.shared.countsDownloads = countsDownloads
        next()
    }

    private var pageDots: some View {
        HStack(spacing: AetherTheme.Spacing.s) {
            ForEach(0..<Self.pageCount, id: \.self) { index in
                Capsule()
                    .fill(index == page ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: index == page ? 18 : 7, height: 7)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Step \(page + 1) of \(Self.pageCount)"))
    }

    private var controls: some View {
        HStack {
            if page > 0 { Button("Back") { page -= 1 } }
            if page < Self.pageCount - 1 { Button("Skip") { complete() }.buttonStyle(.plain).foregroundStyle(.secondary) }
            Spacer()
            if page == Self.pageCount - 1 { Button("Import Files…") { finish(beginImport) } }
            Button(page == Self.pageCount - 1 ? "Explore Wallpapers" : "Continue") {
                if page == Self.pageCount - 1 { finish(complete) } else { page += 1 }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
    }
}

private struct FeatureRow: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: AetherTheme.Spacing.l) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.accentColor)
                .frame(width: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: AetherTheme.Spacing.xs) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
