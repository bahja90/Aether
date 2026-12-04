import SwiftUI

/// Paint where one effect shows on the picture. Bright areas show the effect; dimmed areas
/// keep it off. The mask is a small grid (SceneMask), so it stays tiny inside a Scene file.
struct EffectMaskPainter: View {
    let wallpaper: Wallpaper
    let effectName: LocalizedStringKey
    let save: (SceneMask?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var mask: SceneMask
    @State private var paintsIn = true
    @State private var brush: Double = 3

    init(wallpaper: Wallpaper, effectName: LocalizedStringKey, initial: SceneMask?, save: @escaping (SceneMask?) -> Void) {
        self.wallpaper = wallpaper
        self.effectName = effectName
        self.save = save
        _mask = State(initialValue: (initial?.isValid ?? false) ? initial! : .everywhere)
    }

    private var pictureAspect: CGFloat {
        guard let variant = wallpaper.variants.first, variant.pixelWidth > 0, variant.pixelHeight > 0 else { return 16 / 9 }
        return CGFloat(variant.pixelWidth) / CGFloat(variant.pixelHeight)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Paint Where It Shows").font(.title2.bold())
                Text(effectName).font(.headline).foregroundStyle(.secondary)
            }
            Text("Drag over the picture. The effect shows in the bright areas and stays off where the picture is dimmed.")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 14) {
                AetherSegmented("Brush", selection: $paintsIn, options: [true, false]) {
                    $0 ? "Show effect" : "Hide effect"
                }
                .fixedSize()
                LabeledContent("Brush size") { AetherSlider("Brush size", value: $brush, in: 1...8, step: 0.5) }
                    .frame(maxWidth: 260)
                Spacer(minLength: 8)
                Button("Show Everywhere") { mask = .everywhere }.buttonStyle(SoftButtonStyle())
                Button("Hide Everywhere") { mask = .nowhere }.buttonStyle(SoftButtonStyle())
            }
            GeometryReader { geometry in
                let size = fittedSize(in: geometry.size)
                ZStack {
                    WallpaperMediaView(wallpaper: wallpaper, scalingMode: .fit, isPlaybackEnabled: false, stillThumbnail: true)
                    MaskShade(mask: mask)
                }
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    guard size.width > 0, size.height > 0 else { return }
                    let point = CGPoint(x: min(max(drag.location.x / size.width, 0), 1),
                                        y: min(max(drag.location.y / size.height, 0), 1))
                    mask.paint(at: point, radius: brush, show: paintsIn)
                })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Picture to paint on")
            }
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }.buttonStyle(SoftButtonStyle())
                Spacer()
                Button("Save") {
                    save(mask.coversEverything ? nil : mask)
                    dismiss()
                }
                .buttonStyle(RibbonButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 780, height: 640)
    }

    private func fittedSize(in available: CGSize) -> CGSize {
        guard available.width > 0, available.height > 0 else { return .zero }
        let width = min(available.width, available.height * pictureAspect)
        return CGSize(width: width, height: width / pictureAspect)
    }
}

/// Dims the cells where the effect is off; leaves the shown areas clear.
private struct MaskShade: View {
    let mask: SceneMask

    var body: some View {
        let cells = mask.bytes
        Canvas { context, size in
            let cellWidth = size.width / CGFloat(SceneMask.columns)
            let cellHeight = size.height / CGFloat(SceneMask.rows)
            for row in 0..<SceneMask.rows {
                for column in 0..<SceneMask.columns {
                    let shown = Double(cells[row * SceneMask.columns + column]) / 255
                    guard shown < 0.999 else { continue }
                    let rect = CGRect(x: CGFloat(column) * cellWidth, y: CGFloat(row) * cellHeight,
                                      width: cellWidth + 0.5, height: cellHeight + 0.5)
                    context.fill(Path(rect), with: .color(Color(red: 0.055, green: 0.047, blue: 0.141).opacity(0.7 * (1 - shown))))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
