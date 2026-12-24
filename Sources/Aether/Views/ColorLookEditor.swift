import SwiftUI

/// Colours for one wallpaper: one-click looks and five sliders (0.67). The file is never changed,
/// and "Original" is always one click away.
struct ColorLookEditor: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @State private var showsSliders = false

    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }
    private var look: ColorLook { current.activeLook ?? ColorLook() }

    var body: some View {
        GroupBox("Colors") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Change this wallpaper’s colors. The file itself stays as it is.")
                    .font(.caption).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(ColorLook.presets) { preset in
                        LookTile(preset: preset, colors: wallpaper.palette, isSelected: preset.look == look) {
                            save(preset.look)
                        }
                    }
                }
                DisclosureGroup("Adjust yourself", isExpanded: $showsSliders) {
                    VStack(spacing: 10) {
                        slider("Brightness", \.brightness)
                        slider("Contrast", \.contrast)
                        slider("Saturation", \.saturation)
                        slider("Warmth", \.warmth)
                        slider("Hue", \.hue)
                    }
                    .padding(.top, 8)
                }
                if !look.isNeutral {
                    Button("Back to the Original Colors") { save(ColorLook()) }
                        .buttonStyle(SoftButtonStyle())
                }
            }
            .padding(.top, 5)
        }
    }

    private func slider(_ title: LocalizedStringKey, _ key: WritableKeyPath<ColorLook, Double>) -> some View {
        SliderRow(title) {
            AetherSlider(title, value: Binding(
                get: { look[keyPath: key] },
                set: { value in
                    var copy = look
                    // The middle holds on a little, so "no change" is easy to find again.
                    copy[keyPath: key] = abs(value) < 0.03 ? 0 : value
                    save(copy)
                }), in: -1...1)
        }
    }

    /// Saves the colours and shows them on the desktop at once if this wallpaper is showing.
    private func save(_ look: ColorLook) {
        guard look.normalized != self.look else { return }
        library.setColorLook(look, for: current)
        engine.wallpaperDidChange(current, library: library, displayManager: displays)
    }
}

/// A one-click look, shown on the wallpaper's own colours.
private struct LookTile: View {
    let preset: ColorLook.Preset
    let colors: WallpaperPalette
    let isSelected: Bool
    let choose: () -> Void

    private var swatch: [Color] {
        [colors.primary, colors.secondary, colors.accent].map { hex in
            let value = preset.look.apply(to: Self.components(hex))
            return Color(.sRGB, red: Double(value.x), green: Double(value.y), blue: Double(value.z))
        }
    }

    /// "RRGGBB" as 0…1; middle grey when it can't be read.
    static func components(_ hex: String) -> SIMD3<Float> {
        guard let number = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else {
            return SIMD3(0.5, 0.5, 0.5)
        }
        return SIMD3(Float((number >> 16) & 255) / 255, Float((number >> 8) & 255) / 255, Float(number & 255) / 255)
    }

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 5) {
                LinearGradient(colors: swatch, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isSelected ? AnyShapeStyle(AetherTheme.ribbon) : AnyShapeStyle(Color.primary.opacity(0.12)),
                                          lineWidth: isSelected ? 2.5 : 1)
                    }
                Text(LocalizedStringKey(preset.name))
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LocalizedStringKey(preset.name)))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, choose)
    }
}
