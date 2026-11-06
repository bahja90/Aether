import SwiftUI

struct OnboardingView: View {
    let complete: () -> Void
    @State private var page = 0

    private let pages: [(String, String, String)] = [
        ("sparkles", "Make your desktop yours", "Import premium static or animated wallpapers and preview them before applying."),
        ("display.2", "Designed for every display", "Aether detects Retina, 4K, 5K, 6K, and ultrawide displays and remembers each assignment."),
        ("leaf", "Power-aware by design", "Animation can pause on battery, in Low Power Mode, or while another app is full screen.")
    ]

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: pages[page].0)
                .font(.system(size: 58, weight: .light))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.purple)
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
                Button("Skip") { complete() }.buttonStyle(.plain)
                Spacer()
                Button(page == pages.count - 1 ? "Get Started" : "Continue") {
                    if page == pages.count - 1 { complete() } else { page += 1 }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(36)
        .frame(width: 660, height: 460)
        .interactiveDismissDisabled()
    }
}
