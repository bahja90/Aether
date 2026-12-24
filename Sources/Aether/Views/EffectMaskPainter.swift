import AppKit
import SwiftUI

/// Paint where one effect shows on the picture. A new area starts empty: you paint the parts
/// where the effect should appear and see the effect itself appear there as you paint. The
/// mask is a small grid (SceneMask), so it stays tiny inside a Scene file.
struct EffectMaskPainter: View {
    let wallpaper: Wallpaper
    let layer: SceneLayer
    let save: (SceneMask?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var mask: SceneMask
    @State private var erasing = false
    @State private var brush: Double = 3
    @State private var pointer: CGPoint?
    @State private var history: [SceneMask] = []
    @State private var stroking = false

    init(wallpaper: Wallpaper, layer: SceneLayer, save: @escaping (SceneMask?) -> Void) {
        self.wallpaper = wallpaper
        self.layer = layer
        self.save = save
        // An area painted before opens as it was; otherwise start empty and paint it in.
        let existing = layer.mask.flatMap { $0.isValid && !$0.coversEverything ? $0 : nil }
        _mask = State(initialValue: existing ?? .nowhere)
    }

    private var effectName: LocalizedStringKey { LocalizedStringKey(layer.kind.title) }
    private var isEmpty: Bool { mask.bytes.allSatisfy { $0 == 0 } }

    private var pictureAspect: CGFloat {
        guard let variant = wallpaper.variants.first, variant.pixelWidth > 0, variant.pixelHeight > 0 else { return 16 / 9 }
        return CGFloat(variant.pixelWidth) / CGFloat(variant.pixelHeight)
    }

    /// The wallpaper with only this effect, using the area being painted, so the preview shows
    /// the real effect exactly where it will appear on the desktop.
    private var livePreview: Wallpaper {
        var copy = wallpaper
        var shown = layer
        shown.isEnabled = true
        shown.mask = mask
        copy.sceneLayers = [shown]
        copy.cropPosition = .center
        return copy
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Paint Where It Shows").font(.title2.bold())
                Text(effectName).font(.headline).foregroundStyle(.secondary)
            }
            steps
            toolbar
            GeometryReader { geometry in
                let size = fittedSize(in: geometry.size)
                canvas(size: size)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 10) {
                Button("Cancel", role: .cancel) { dismiss() }.buttonStyle(SoftButtonStyle())
                Spacer()
                if isEmpty {
                    Text("Paint an area first, or press Fill All to show the effect everywhere.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("Save") {
                    save(mask.coversEverything ? nil : mask)
                    dismiss()
                }
                .buttonStyle(RibbonButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
                .disabled(isEmpty)
            }
        }
        .padding(24)
        .panelFrame(width: 820, height: 700)
    }

    /// Three numbered steps: this is a sequence, so the numbers carry meaning.
    private var steps: some View {
        HStack(spacing: 18) {
            step(1, "Paint over the parts where the effect should show")
            step(2, "Switch to Erase to take parts away")
            step(3, "Save")
        }
        .font(.callout)
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 7) {
            Text(verbatim: "\(number)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(AetherTheme.onRibbon)
                .frame(width: 20, height: 20)
                .background(Circle().fill(AetherTheme.ribbon))
            Text(text).foregroundStyle(.secondary)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 14) {
            AetherSegmented("Brush", selection: $erasing, options: [false, true]) {
                $0 ? "Erase" : "Paint"
            }
            .fixedSize()
            LabeledContent("Brush size") { AetherSlider("Brush size", value: $brush, in: 1...8, step: 0.5) }
                .frame(maxWidth: 240)
            Spacer(minLength: 8)
            Button { if let last = history.popLast() { mask = last } } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                .buttonStyle(SoftButtonStyle())
                .disabled(history.isEmpty)
                .keyboardShortcut("z", modifiers: .command)
            Button("Fill All") { remember(); mask = .everywhere }.buttonStyle(SoftButtonStyle())
            Button("Clear All") { remember(); mask = .nowhere }.buttonStyle(SoftButtonStyle())
        }
    }

    @ViewBuilder private func canvas(size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            // Stills show the real effect live; videos show their poster (the effect still
            // appears in the painted area on the desktop).
            if wallpaper.kind == .staticImage {
                WallpaperMediaView(wallpaper: livePreview, scalingMode: .fit)
            } else {
                WallpaperMediaView(wallpaper: wallpaper, scalingMode: .fit, isPlaybackEnabled: false, stillThumbnail: true)
            }
            MaskShade(mask: mask)
            if isEmpty, pointer == nil {
                Label("Paint here", systemImage: "paintbrush.pointed")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(AetherTheme.night.opacity(0.7)))
                    .frame(width: size.width, height: size.height)
                    .allowsHitTesting(false)
            }
            if let pointer {
                // The brush at its real size: solid when painting, dashed when erasing.
                let diameter = max(8, 2 * brush * size.width / CGFloat(SceneMask.columns))
                Circle()
                    .strokeBorder(.white, style: StrokeStyle(lineWidth: 2, dash: erasing ? [5, 4] : []))
                    .background(Circle().fill((erasing ? Color.black : AetherTheme.violet).opacity(0.18)))
                    .shadow(color: .black.opacity(0.6), radius: 2)
                    .frame(width: diameter, height: diameter)
                    .position(pointer)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let location): pointer = location
            case .ended: pointer = nil
            }
        }
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            guard size.width > 0, size.height > 0 else { return }
            if !stroking { stroking = true; remember() }
            pointer = drag.location
            let point = CGPoint(x: min(max(drag.location.x / size.width, 0), 1),
                                y: min(max(drag.location.y / size.height, 0), 1))
            mask.paint(at: point, radius: brush, show: !erasing)
        }.onEnded { _ in stroking = false })
        .accessibilityLabel("Picture to paint on")
    }

    private func remember() {
        history.append(mask)
        if history.count > 30 { history.removeFirst() }
    }

    private func fittedSize(in available: CGSize) -> CGSize {
        guard available.width > 0, available.height > 0 else { return .zero }
        let width = min(available.width, available.height * pictureAspect)
        return CGSize(width: width, height: width / pictureAspect)
    }
}

/// Dims where the effect is off and tints the painted area violet, so what has been painted is
/// always clear, even on dark pictures.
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
                    let rect = CGRect(x: CGFloat(column) * cellWidth, y: CGFloat(row) * cellHeight,
                                      width: cellWidth + 0.5, height: cellHeight + 0.5)
                    if shown < 0.999 {
                        context.fill(Path(rect), with: .color(Color(red: 0.055, green: 0.047, blue: 0.141).opacity(0.62 * (1 - shown))))
                    }
                    if shown > 0.001 {
                        context.fill(Path(rect), with: .color(Color(red: 0.56, green: 0.36, blue: 1.0).opacity(0.16 * shown)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
