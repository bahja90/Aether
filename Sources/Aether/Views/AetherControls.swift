import SwiftUI

/// Aether's own segmented control. The system one ignores `.tint` on macOS and draws
/// in the system blue, so pickers that the owner sees every day use this instead.
struct AetherSegmented<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> LocalizedStringKey

    init(_ title: LocalizedStringKey, selection: Binding<Value>, options: [Value],
         label: @escaping (Value) -> LocalizedStringKey) {
        self.title = title
        self._selection = selection
        self.options = options
        self.label = label
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = option }
                } label: {
                    Text(label(option))
                        .font(.callout.weight(isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 8)
                        .foregroundStyle(isSelected ? AetherTheme.onRibbon : .primary)
                        .background {
                            if isSelected {
                                Capsule().fill(AetherTheme.ribbon)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(.white.opacity(0.08)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
        .focusEffectDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// Aether's slider: a violet gradient track and a white knob. It keeps the system slider's
/// accessibility (VoiceOver and keyboard adjustment) through `accessibilityRepresentation`.
struct AetherSlider<V: BinaryFloatingPoint>: View where V.Stride: BinaryFloatingPoint {
    @Binding var value: V
    let range: ClosedRange<V>
    var step: V?
    let label: LocalizedStringKey

    init(_ label: LocalizedStringKey, value: Binding<V>, in range: ClosedRange<V>, step: V? = nil) {
        self.label = label
        self._value = value
        self.range = range
        self.step = step
    }

    private var span: Double { max(Double(range.upperBound - range.lowerBound), .ulpOfOne) }
    private var fraction: Double {
        let raw = (Double(value) - Double(range.lowerBound)) / span
        return raw.isFinite ? min(max(raw, 0), 1) : 0
    }

    static func snapped(_ raw: Double, lower: Double, upper: Double, step: Double?) -> Double {
        var result = min(max(raw, lower), upper)
        if let step, step > 0 {
            result = lower + ((result - lower) / step).rounded() * step
            result = min(max(result, lower), upper)
        }
        return result
    }

    private func set(fraction newFraction: Double) {
        let raw = Double(range.lowerBound) + newFraction * span
        value = V(Self.snapped(raw, lower: Double(range.lowerBound), upper: Double(range.upperBound),
                               step: step.map(Double.init)))
    }

    var body: some View {
        GeometryReader { geometry in
            let knob: CGFloat = 16
            let width = max(geometry.size.width - knob, 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.14)).frame(height: 4)
                Capsule().fill(AetherTheme.ribbon)
                    .frame(width: knob / 2 + width * fraction, height: 4)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .frame(width: knob, height: knob)
                    .offset(x: width * fraction)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                set(fraction: Double((drag.location.x - knob / 2) / width))
            })
        }
        .frame(height: 20)
        .accessibilityRepresentation {
            if let step {
                Slider(value: $value, in: range, step: V.Stride(step)) { Text(label) }
            } else {
                Slider(value: $value, in: range) { Text(label) }
            }
        }
    }
}

/// The details panel's close button: a solid dark circle with a white outline, so it stays
/// visible on bright and dark wallpapers alike.
struct PanelCloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Circle().fill(AetherTheme.night.opacity(0.85)))
                .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help("Close wallpaper details (Esc)")
        .accessibilityLabel("Close wallpaper details")
    }
}

/// A quiet secondary button: soft glass fill, readable label, no blue. For actions next to a
/// ribbon button (Edit, Select All), so they are visible without competing with the main action.
struct SoftButtonStyle: ButtonStyle {
    var destructive = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .foregroundStyle(destructive ? AnyShapeStyle(Color.red.opacity(0.85)) : AnyShapeStyle(.primary))
            .padding(.horizontal, 12)
            .frame(minHeight: 28)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(configuration.isPressed ? 0.12 : 0.07)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}
