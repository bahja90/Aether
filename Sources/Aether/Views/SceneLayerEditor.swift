import SwiftUI

/// A first procedural layer editor, not a depth-map or arbitrary foreground-mask editor.
struct SceneLayerEditor: View {
    let wallpaper: Wallpaper
    @EnvironmentObject private var library: WallpaperLibrary
    @Environment(\.openSettings) private var openSettings
    private var current: Wallpaper { library.wallpaper(id: wallpaper.id) ?? wallpaper }

    var body: some View {
        GroupBox("Scene Layers · Experimental") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Stack up to four atmospheric layers over your image. Saved automatically; apply the wallpaper to update the desktop.")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(Array(current.effectiveSceneLayers.enumerated()), id: \.element.id) { index, layer in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle(layer.kind.rawValue, isOn: value(layer.id, \.isEnabled, fallback: true))
                            Spacer(minLength: 4)
                            Button { move(layer.id, by: -1) } label: { Image(systemName: "arrow.up") }
                                .disabled(index == 0).help("Move layer earlier")
                            Button { move(layer.id, by: 1) } label: { Image(systemName: "arrow.down") }
                                .disabled(index == current.effectiveSceneLayers.count - 1).help("Move layer later")
                            Button(role: .destructive) { remove(layer.id) } label: { Image(systemName: "trash") }
                                .help("Remove layer")
                        }
                        .toggleStyle(.checkbox)
                        Slider(value: value(layer.id, \.intensity, fallback: 0.6), in: 0...1) { Text("Intensity") }
                        Slider(value: value(layer.id, \.speed, fallback: 1), in: 0.1...3) { Text("Layer speed") }
                        Toggle("React to microphone loudness", isOn: value(layer.id, \.reactsToAudio, fallback: false))
                            .toggleStyle(.checkbox).font(.caption)
                    }
                    .padding(10).background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
                Menu("Add Layer") {
                    ForEach(SceneLayerKind.allCases) { kind in
                        Button(kind.rawValue) {
                            var layers = current.effectiveSceneLayers
                            layers.append(SceneLayer(kind: kind))
                            library.setSceneLayers(layers, for: current)
                        }
                    }
                }
                .disabled(current.effectiveSceneLayers.count >= SceneLayer.limit)
                if current.effectiveSceneLayers.contains(where: \.reactsToAudio) {
                    Button("Configure Audio Input in Settings…") { openSettings() }
                    Text("Microphone input is off by default. Enable it explicitly in Settings → Performance. System audio capture is not included.")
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
            library.setSceneLayers(layers, for: current)
        })
    }
    private func remove(_ id: UUID) { library.setSceneLayers(current.effectiveSceneLayers.filter { $0.id != id }, for: current) }
    private func move(_ id: UUID, by offset: Int) {
        var layers = current.effectiveSceneLayers
        guard let index = layers.firstIndex(where: { $0.id == id }), layers.indices.contains(index + offset) else { return }
        layers.swapAt(index, index + offset)
        library.setSceneLayers(layers, for: current)
    }
}
