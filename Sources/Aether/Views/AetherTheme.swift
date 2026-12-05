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
/// first so translucent colour never reveals whatever is behind the window
/// (the cause of light-grey content behind white text in Dark mode).
///
/// Aurora design (0.57): the wallpaper's colours glow as two soft, slowly drifting lights
/// behind the whole window. Dark mode sits on the brand's night colour.
struct AetherBackground: View {
    let palette: [Color]
    var animationKey: UUID?
    /// Only the main window drifts; sheets get a still glow so their layout never moves.
    var drifts = true
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let increased = contrast == .increased
        let glow = AetherTheme.glowOpacity(colorScheme: colorScheme, increasedContrast: increased)
        let first = palette.first ?? AetherTheme.violet
        let second = palette.count > 1 ? palette[palette.count - 1] : AetherTheme.orchid
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                (colorScheme == .dark ? AetherTheme.night : Color(nsColor: .windowBackgroundColor))
                    .frame(width: size.width, height: size.height)
                if !palette.isEmpty, drifts, !reduceMotion {
                    // The drifting lights are moved by Core Animation, outside the app: a SwiftUI
                    // repeat-forever animation recomputed the window's layout on every frame and
                    // kept about 10% of a processor core busy whenever the main window was open.
                    AuroraDriftLights(first: first, second: second, glow: glow, animateChanges: animationKey)
                        .frame(width: size.width, height: size.height)
                } else if !palette.isEmpty {
                    // Soft round lights: blurred circles fade to nothing on every side, so they
                    // never leave a hard edge (the "white band" in 0.58/0.59).
                    let diameter = max(size.width, size.height) * 0.6
                    Circle().fill(first.opacity(glow))
                        .frame(width: diameter, height: diameter)
                        .blur(radius: diameter * 0.22)
                        .position(x: size.width * 0.24, y: size.height * 0.3)
                    Circle().fill(second.opacity(glow * 0.85))
                        .frame(width: diameter * 0.9, height: diameter * 0.9)
                        .blur(radius: diameter * 0.22)
                        .position(x: size.width * 0.74, y: size.height * 0.82)
                }
            }
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: animationKey)
        .accessibilityHidden(true)
    }
}

/// The main window's two soft lights, drifting slowly for 16 seconds each way. Core Animation
/// runs the drift in the window server, so the app does no work per frame. Each light is a radial
/// gradient shaped like the blurred circle it replaces (a disk blurred by 0.44 of its radius).
struct AuroraDriftLights: NSViewRepresentable {
    let first: Color
    let second: Color
    let glow: Double
    /// Colour changes fade over 0.8 s when this changes (a newly previewed wallpaper).
    let animateChanges: UUID?

    func makeNSView(context: Context) -> AuroraDriftView { AuroraDriftView() }

    func updateNSView(_ view: AuroraDriftView, context: Context) {
        view.setColors([NSColor(first).withAlphaComponent(glow), NSColor(second).withAlphaComponent(glow * 0.85)],
                       animated: view.lastKey != animateChanges)
        view.lastKey = animateChanges
    }
}

final class AuroraDriftView: NSView {
    var lastKey: UUID?
    private let lights = [CAGradientLayer(), CAGradientLayer()]
    private var colors: [NSColor] = []
    private var laidOutSize: CGSize = .zero
    /// Opacity of the blurred circle from its centre to its outer edge (2.32 × its radius).
    static let falloff: [(location: Double, alpha: Double)] = [
        (0, 0.99), (0.2, 0.89), (0.3, 0.76), (0.4, 0.57), (0.5, 0.36),
        (0.6, 0.19), (0.7, 0.08), (0.8, 0.03), (0.9, 0.007), (1, 0)
    ]
    /// Start and end of each light's drift, as fractions of the window (top-left origin).
    static let paths: [(from: CGPoint, to: CGPoint, scale: CGFloat)] = [
        (CGPoint(x: 0.24, y: 0.3), CGPoint(x: 0.3, y: 0.22), 1),
        (CGPoint(x: 0.74, y: 0.82), CGPoint(x: 0.8, y: 0.74), 0.9)
    ]

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for light in lights {
            light.type = .radial
            light.startPoint = CGPoint(x: 0.5, y: 0.5)
            light.endPoint = CGPoint(x: 1, y: 1)
            light.locations = Self.falloff.map { NSNumber(value: $0.location) }
            layer?.addSublayer(light)
        }
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func setColors(_ new: [NSColor], animated: Bool) {
        guard new != colors else { return }
        colors = new
        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(0.8)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        } else {
            CATransaction.setDisableActions(true)
        }
        for (light, color) in zip(lights, new) {
            let base = color.usingColorSpace(.sRGB) ?? color
            light.colors = Self.falloff.map { base.withAlphaComponent(base.alphaComponent * $0.alpha).cgColor }
        }
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        let size = bounds.size
        guard size != laidOutSize, size.width > 0, size.height > 0 else { return }
        laidOutSize = size
        let diameter = max(size.width, size.height) * 0.6
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (light, path) in zip(lights, Self.paths) {
            let side = diameter * path.scale * 2.32
            light.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            // Layers measure y from the bottom; the fractions above measure it from the top.
            let from = CGPoint(x: size.width * path.from.x, y: size.height * (1 - path.from.y))
            let to = CGPoint(x: size.width * path.to.x, y: size.height * (1 - path.to.y))
            light.position = from
            let drift = CABasicAnimation(keyPath: "position")
            drift.fromValue = NSValue(point: from)
            drift.toValue = NSValue(point: to)
            drift.duration = 16
            drift.autoreverses = true
            drift.repeatCount = .infinity
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            drift.isRemovedOnCompletion = false
            light.add(drift, forKey: "drift")
        }
        CATransaction.commit()
    }
}

// MARK: Aurora design tokens

extension AetherTheme {
    /// Colours of the Aether monogram's ribbon.
    static let sky = Color(red: 0.49, green: 0.77, blue: 1.0)
    static let periwinkle = Color(red: 0.60, green: 0.65, blue: 1.0)
    static let violet = Color(red: 0.56, green: 0.36, blue: 1.0)
    static let orchid = Color(red: 0.89, green: 0.42, blue: 1.0)
    static let ember = Color(red: 1.0, green: 0.62, blue: 0.48)
    static let night = Color(red: 0.055, green: 0.047, blue: 0.141)
    static let live = Color(red: 0.43, green: 0.91, blue: 0.66)
    /// Links: a light violet that reads on the dark glass, never the system blue.
    static let link = Color(red: 0.74, green: 0.62, blue: 1.0)

    static let ribbon = LinearGradient(colors: [sky, periwinkle, violet, orchid, ember],
                                       startPoint: .leading, endPoint: .trailing)
    /// Text on the ribbon gradient.
    static let onRibbon = Color(red: 0.055, green: 0.047, blue: 0.141)

    /// Behind-the-window glow: blurred and far from text, so it may be stronger than the old tint.
    static func glowOpacity(colorScheme: ColorScheme, increasedContrast: Bool) -> Double {
        if increasedContrast { return 0.12 }
        return colorScheme == .dark ? 0.42 : 0.22
    }
}

/// The main action: the logo's ribbon gradient with dark text.
struct RibbonButtonStyle: ButtonStyle {
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font((compact ? Font.callout : Font.body).weight(.semibold))
            .foregroundStyle(AetherTheme.onRibbon)
            .padding(.horizontal, compact ? 12 : 16)
            .frame(minHeight: compact ? 28 : 36)
            .background(AetherTheme.ribbon, in: RoundedRectangle(cornerRadius: compact ? 9 : 12, style: .continuous))
            .shadow(color: AetherTheme.violet.opacity(isEnabled ? 0.35 : 0), radius: 10, y: 5)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Square glass icon button (Try, Favorite, Close…).
struct GlassIconButtonStyle: ButtonStyle {
    var size: CGFloat = 36
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.42, weight: .semibold))
            .frame(width: size, height: size)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).strokeBorder(.white.opacity(0.12)))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
    }
}

/// Switch whose "on" track is the ribbon gradient.
struct AuroraToggleStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                configuration.label
                Spacer(minLength: 8)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? AnyShapeStyle(AetherTheme.ribbon) : AnyShapeStyle(Color.primary.opacity(0.18)))
                    Circle().fill(.white).padding(2).shadow(radius: 1, y: 1)
                }
                .frame(width: 38, height: 22)
                .animation(reduceMotion ? nil : .spring(duration: 0.25), value: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// Frosted panel used by the sidebar and the inspector.
struct GlassPanel: ViewModifier {
    var radius: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.1)))
    }
}

extension View {
    func glassPanel(radius: CGFloat = 18) -> some View { modifier(GlassPanel(radius: radius)) }
}

/// One filter chip in the gallery header.
struct AuroraChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 13).frame(height: 30)
                .foregroundStyle(isOn ? Color(nsColor: .windowBackgroundColor) : Color.primary.opacity(0.75))
                .background(
                    Capsule().fill(isOn ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Color.primary.opacity(0.07)))
                )
                .overlay(Capsule().strokeBorder(Color.primary.opacity(isOn ? 0 : 0.1)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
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
        // A solid tint instead of a live blur: dozens of badges blurring during a scroll is
        // one of the costliest things a gallery can draw.
        .background(AetherTheme.night.opacity(0.62), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }
}

extension View {
    /// Shows a Link or a link-like Button in Aether's violet instead of the system blue.
    func aetherLink() -> some View {
        buttonStyle(.plain)
            .foregroundStyle(AetherTheme.link)
            .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
    }
}
