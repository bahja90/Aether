import SwiftUI

/// Built-in effects layered over a wallpaper (up to four). Effects are code inside Aether;
/// a wallpaper only stores which ones are on and their settings.
struct SceneLayerEditor: View {
    let wallpaper: Wallpaper
    /// Studio: the artist can offer sliders to people who use the Scene.
    var authoring = false
    @State private var paintingLayerID: UUID?
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @Environment(\.openSettings) private var openSettings
    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }

    private var availableLayerKinds: [SceneLayerKind] {
        SceneLayerKind.allCases.filter { kind in
            !current.effectiveSceneLayers.contains { $0.kind == kind }
        }
    }

    var body: some View {
        GroupBox("Scene Effects") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Add up to four effects. Changes show on the desktop straight away.")
                    .font(.caption).foregroundStyle(.secondary)
                artistSliders
                if current.kind == .animated {
                    Text("Over videos, only effects that add something (snow, rain, sparks, light) are drawn. Effects that move the picture itself need a still image.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(Array(current.effectiveSceneLayers.enumerated()), id: \.element.id) { index, layer in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle(LocalizedStringKey(layer.kind.title), isOn: value(layer.id, \.isEnabled, fallback: true))
                                .help(layer.kind.summary)
                            Spacer(minLength: 4)
                            Button { move(layer.id, by: -1) } label: { Image(systemName: "arrow.up") }
                                .disabled(index == 0).help("Move layer earlier").accessibilityLabel("Move layer earlier")
                            Button { move(layer.id, by: 1) } label: { Image(systemName: "arrow.down") }
                                .disabled(index == current.effectiveSceneLayers.count - 1).help("Move layer later").accessibilityLabel("Move layer later")
                            Button(role: .destructive) { remove(layer.id) } label: { Image(systemName: "trash") }
                                .help("Remove layer").accessibilityLabel("Remove layer")
                        }
                        .toggleStyle(.checkbox)
                        SliderRow("Intensity") { AetherSlider("Intensity", value: value(layer.id, \.intensity, fallback: 0.6), in: 0...1) }
                        SliderRow("Layer speed") { AetherSlider("Layer speed", value: value(layer.id, \.speed, fallback: 1), in: 0.1...3) }
                        Toggle("React to microphone loudness", isOn: value(layer.id, \.reactsToAudio, fallback: false))
                            .toggleStyle(.checkbox).font(.caption)
                        maskRow(layer)
                        if authoring { artistControlEditor(layer) }
                    }
                    .padding(10).background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
                Menu("Add Effect") {
                    ForEach(availableLayerKinds) { kind in
                        Button {
                            var layers = current.effectiveSceneLayers
                            guard layers.count < SceneLayer.limit,
                                  !layers.contains(where: { $0.kind == kind }) else { return }
                            layers.append(SceneLayer(kind: kind))
                            save(layers)
                        } label: {
                            Text(LocalizedStringKey(kind.title)) + Text(verbatim: "  ") + Text(kind.summary).foregroundColor(.secondary)
                        }
                        .disabled(current.kind == .animated && kind.needsPicture)
                    }
                }
                .disabled(availableLayerKinds.isEmpty || current.effectiveSceneLayers.count >= SceneLayer.limit)
                if availableLayerKinds.isEmpty {
                    Text("All effects added. Remove a layer to add it again.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if current.effectiveSceneLayers.contains(where: { $0.reactsToAudio || $0.kind == .visualiser }) {
                    Button("Configure Audio Input in Settings…") { openSettings() }
                    Text("Microphone input is off by default. Turn it on in Settings → Playback. System audio capture is not included.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 5)
        }
        .sheet(item: Binding(get: { paintingLayerID.map(PaintTarget.init) }, set: { paintingLayerID = $0?.id })) { target in
            if let layer = current.effectiveSceneLayers.first(where: { $0.id == target.id }) {
                EffectMaskPainter(wallpaper: current, layer: layer) { mask in
                    setMask(mask, for: layer.id)
                }
            }
        }
    }

    private struct PaintTarget: Identifiable { let id: UUID }

    /// Where the effect shows: everywhere, or an area painted on the picture.
    @ViewBuilder private func maskRow(_ layer: SceneLayer) -> some View {
        let painted = layer.mask.map { $0.isValid && !$0.coversEverything } ?? false
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: painted ? "paintbrush.pointed.fill" : "rectangle.dashed")
                    .foregroundStyle(painted ? AetherTheme.violet : .secondary)
                if painted { Text("Shows only in a painted area") } else { Text("Shows on the whole picture") }
            }
            .font(.caption).foregroundStyle(.secondary)
            // Side by side when the panel is wide enough, otherwise one under the other, so a
            // button label never breaks onto two lines.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { maskButtons(layer, painted: painted) }
                VStack(alignment: .leading, spacing: 6) { maskButtons(layer, painted: painted) }
            }
        }
    }

    @ViewBuilder private func maskButtons(_ layer: SceneLayer, painted: Bool) -> some View {
        Button { paintingLayerID = layer.id } label: {
            if painted {
                Label("Edit Painted Area…", systemImage: "paintbrush.pointed")
            } else {
                Label("Paint an Area…", systemImage: "paintbrush.pointed")
            }
        }
        .buttonStyle(SoftButtonStyle())
        .lineLimit(1)
        .fixedSize()
        .disabled(current.playableURL == nil)
        .help("Paint over the picture to choose where this effect appears")
        if painted {
            Button("Show Everywhere") { setMask(nil, for: layer.id) }
                .buttonStyle(SoftButtonStyle())
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// Studio only: the artist offers this effect's strength or speed as a named slider.
    @ViewBuilder private func artistControlEditor(_ layer: SceneLayer) -> some View {
        let offered = Binding<Bool>(
            get: { layer.artistControl != nil },
            set: { on in setControl(on ? SceneArtistControl(label: "", setting: .intensity) : nil, for: layer.id) })
        Toggle("Offer a slider to people who use this Scene", isOn: offered)
            .toggleStyle(.checkbox).font(.caption)
        if let control = layer.artistControl {
            HStack(spacing: 10) {
                TextField("Slider name, for example “Snowfall”", text: Binding(
                    get: { control.label },
                    set: { text in
                        var copy = control
                        copy.label = String(text.prefix(SceneArtistControl.maximumLabelLength))
                        setControl(copy, for: layer.id)
                    }))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 220)
                AetherSegmented("Slider changes", selection: Binding(
                    get: { control.setting },
                    set: { setting in var copy = control; copy.setting = setting; setControl(copy, for: layer.id) }
                ), options: SceneArtistControl.Setting.allCases) { LocalizedStringKey($0.rawValue) }
                .fixedSize()
            }
        }
    }

    /// For people using a Scene: the sliders its artist offered, with the artist's names.
    @ViewBuilder private var artistSliders: some View {
        let offered = current.effectiveSceneLayers.filter { $0.artistControl != nil }
        if !authoring, !offered.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("From the artist").font(.headline)
                ForEach(offered) { layer in
                    if let control = layer.artistControl {
                        LabeledContent {
                            if control.setting == .speed {
                                AetherSlider(LocalizedStringKey(sliderName(control, layer)), value: value(layer.id, \.speed, fallback: 1), in: 0.1...3)
                            } else {
                                AetherSlider(LocalizedStringKey(sliderName(control, layer)), value: value(layer.id, \.intensity, fallback: 0.6), in: 0...1)
                            }
                        } label: {
                            Text(verbatim: sliderName(control, layer))
                        }
                    }
                }
            }
            .padding(10)
            .background(AetherTheme.violet.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func sliderName(_ control: SceneArtistControl, _ layer: SceneLayer) -> String {
        let label = control.safeLabel
        return label.isEmpty ? String(localized: String.LocalizationValue(layer.kind.title)) : label
    }

    private func setMask(_ mask: SceneMask?, for id: UUID) {
        var layers = current.effectiveSceneLayers
        guard let index = layers.firstIndex(where: { $0.id == id }) else { return }
        layers[index].mask = (mask?.coversEverything ?? true) ? nil : mask
        save(layers)
    }

    private func setControl(_ control: SceneArtistControl?, for id: UUID) {
        var layers = current.effectiveSceneLayers
        guard let index = layers.firstIndex(where: { $0.id == id }) else { return }
        layers[index].artistControl = control
        save(layers)
    }

    private func value<T>(_ id: UUID, _ key: WritableKeyPath<SceneLayer, T>, fallback: T) -> Binding<T> {
        Binding(get: { current.effectiveSceneLayers.first { $0.id == id }?[keyPath: key] ?? fallback }, set: { value in
            var layers = current.effectiveSceneLayers
            guard let index = layers.firstIndex(where: { $0.id == id }) else { return }
            layers[index][keyPath: key] = value
            save(layers)
        })
    }
    /// Saves the layers and updates the desktop at once if this wallpaper is showing.
    private func save(_ layers: [SceneLayer]) {
        library.setSceneLayers(layers, for: current)
        engine.wallpaperDidChange(current, library: library, displayManager: displays)
    }
    private func remove(_ id: UUID) { save(current.effectiveSceneLayers.filter { $0.id != id }) }
    private func move(_ id: UUID, by offset: Int) {
        var layers = current.effectiveSceneLayers
        guard let index = layers.firstIndex(where: { $0.id == id }), layers.indices.contains(index + offset) else { return }
        layers.swapAt(index, index + offset)
        save(layers)
    }
}
