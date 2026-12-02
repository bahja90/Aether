import SwiftUI
import AppKit

/// Shared visual tokens so every screen uses the same spacing, radii and type scale.
enum AetherTheme {
    enum Radius {
        static let control: CGFloat = 8
        static let card: CGFloat = 14
        static let hero: CGFloat = 22
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 20
        static let xl: CGFloat = 28
    }

    enum Font {
        static let pageTitle = SwiftUI.Font.system(size: 30, weight: .bold, design: .rounded)
        static let heroTitle = SwiftUI.Font.system(size: 34, weight: .semibold, design: .rounded)
        static let sectionTitle = SwiftUI.Font.title3.weight(.semibold)
    }

    /// Wallpaper-derived tint stays subordinate to legibility: it is drawn over an
    /// opaque window background and is weaker when contrast is increased.
    static func tintOpacity(colorScheme: ColorScheme, increasedContrast: Bool) -> Double {
        if increasedContrast { return 0.06 }
        return colorScheme == .dark ? 0.22 : 0.14
    }

    static func cardHoverScale(reduceMotion: Bool, hovering: Bool) -> CGFloat {
        guard hovering, !reduceMotion else { return 1 }
        return 1.015
    }
}

/// Opaque, appearance-aware backdrop. The window background is always painted
/// first so translucent tint never reveals whatever is behind the window
/// (the cause of light-grey content behind white text in Dark mode).
struct AetherBackground: View {
    let palette: [Color]
    var animationKey: UUID?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let opacity = AetherTheme.tintOpacity(colorScheme: colorScheme, increasedContrast: contrast == .increased)
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            LinearGradient(
                colors: palette.map { $0.opacity(opacity) } + [Color.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.55), value: animationKey)
        .accessibilityHidden(true)
    }
}

/// Large page title with a short, section-specific subtitle.
struct PageHeader<Accessory: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    @ViewBuilder var accessory: () -> Accessory

    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil,
         @ViewBuilder accessory: @escaping () -> Accessory = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AetherTheme.Spacing.m) {
            VStack(alignment: .leading, spacing: AetherTheme.Spacing.xs) {
                Text(title).font(AetherTheme.Font.pageTitle)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            accessory()
        }
    }
}

/// Small rounded badge used on cards and the hero.
struct AetherBadge: View {
    let text: LocalizedStringKey
    var systemImage: String?

    var body: some View {
        Group {
            if let systemImage { Label(text, systemImage: systemImage) } else { Text(text) }
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }
}
