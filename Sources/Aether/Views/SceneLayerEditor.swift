import SwiftUI

/// Built-in effects layered over a wallpaper (up to four). Effects are code inside Aether;
/// a wallpaper only stores which ones are on and their settings.
struct SceneLayerEditor: View {
    let wallpaper: Wallpaper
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
                if current.kind == .animated {
                    Text("Over videos, only effects that add something (snow, rain, sparks, light) are drawn. Effects that move the picture itself need a still image.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(Array(current.effectiveSceneLayers.enumerated()), id: \.element.id) { index, layer in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle(LocalizedStringKey(layer.kind.rawValue), isOn: value(layer.id, \.isEnabled, fallback: true))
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
                        LabeledContent("Intensity") { AetherSlider("Intensity", value: value(layer.id, \.intensity, fallback: 0.6), in: 0...1) }
                        LabeledContent("Layer speed") { AetherSlider("Layer speed", value: value(layer.id, \.speed, fallback: 1), in: 0.1...3) }
                        Toggle("React to microphone loudness", isOn: value(layer.id, \.reactsToAudio, fallback: false))
                            .toggleStyle(.checkbox).font(.caption)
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
                            Text(LocalizedStringKey(kind.rawValue)) + Text(verbatim: "  ") + Text(kind.summary).foregroundColor(.secondary)
                        }
                        .disabled(current.kind == .animated && kind.needsPicture)
                    }
                }
                .disabled(availableLayerKinds.isEmpty || current.effectiveSceneLayers.count >= SceneLayer.limit)
                if availableLayerKinds.isEmpty {
                    Text("All effects added. Remove a layer to add it again.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if current.effectiveSceneLayers.contains(where: \.reactsToAudio) {
                    Button("Configure Audio Input in Settings…") { openSettings() }
                    Text("Microphone input is off by default. Turn it on in Settings → Playback. System audio capture is not included.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 5)
        }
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
