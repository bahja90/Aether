import SwiftUI

/// Settings → Living Scenes: depth tilt, cursor trail and the desktop clock.
struct LivingSceneSettingsView: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var displays: DisplayManager

    private func binding<T>(_ key: WritableKeyPath<LivingSceneSettings, T>) -> Binding<T> {
        Binding(
            get: { engine.livingScene[keyPath: key] },
            set: { value in
                var settings = engine.livingScene
                settings[keyPath: key] = value
                engine.setLivingScene(settings, library: library, displayManager: displays)
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Toggle("Depth tilt for still wallpapers", isOn: binding(\.depthEnabled))
                LabeledContent("Depth strength") {
                    Slider(value: binding(\.depthStrength), in: 0.1...1)
                        .frame(maxWidth: 260)
                        .accessibilityLabel("Depth strength")
                }
                .disabled(!engine.livingScene.depthEnabled)
                Text("Aether works out which parts of a picture are near and far, on this Mac, and gently tilts the scene as the pointer moves. The first time takes a few seconds per wallpaper. You can switch depth off for a single wallpaper in its details.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Depth") }

            Section {
                Toggle("Glowing cursor trail on the desktop", isOn: binding(\.trailEnabled))
                Picker("Trail colours", selection: binding(\.trailStyle)) {
                    ForEach(TrailStyle.allCases) { style in Text(LocalizedStringKey(style.rawValue)).tag(style) }
                }
                .disabled(!engine.livingScene.trailEnabled)
                Text("The trail appears only where the wallpaper is visible, never on top of your windows.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Cursor") }

            Section {
                Toggle("Show a clock on the desktop", isOn: binding(\.clock.isEnabled))
                Group {
                    Picker("Style", selection: binding(\.clock.style)) {
                        ForEach(ClockStyle.allCases) { style in Text(LocalizedStringKey(style.rawValue)).tag(style) }
                    }
                    Picker("Position", selection: binding(\.clock.placement)) {
                        ForEach(ClockPlacement.allCases) { place in Text(LocalizedStringKey(place.rawValue)).tag(place) }
                    }
                    LabeledContent("Size") {
                        Slider(value: binding(\.clock.size), in: 0.5...2)
                            .frame(maxWidth: 260)
                            .accessibilityLabel("Clock size")
                    }
                    Toggle("Show seconds", isOn: binding(\.clock.showsSeconds))
                    Toggle("Show weekday and date", isOn: binding(\.clock.showsDate))
                    Toggle("Let the main subject cover the clock", isOn: binding(\.clock.behindSubject))
                }
                .disabled(!engine.livingScene.clock.isEnabled)
                Text("The clock follows your Mac's language and 12- or 24-hour setting, and stays clear of the menu bar, notch and Dock. With depth on, a character or object in front can overlap it.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Clock") }

            Section {
                Text("Living Scenes apply to still wallpapers. Everything pauses with your other pause settings and when Reduce Motion is on.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Clear Depth Cache") {
                    Task { await DepthMapService.shared.clearCache() }
                }
                .help("Depth maps are re-created the next time they are needed.")
            }
        }
        .formStyle(.grouped)
    }
}

/// Per-wallpaper depth switch shown in wallpaper details.
struct LivingDepthToggle: View {
    @EnvironmentObject private var engine: WallpaperEngine
    let wallpaperID: UUID

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Depth tilt", isOn: Binding(
                get: { engine.isDepthEnabled(for: wallpaperID) },
                set: { engine.setDepth($0, for: wallpaperID) }
            ))
            .disabled(!engine.livingScene.depthEnabled)
            Text(engine.livingScene.depthEnabled
                 ? "Move the pointer over the preview to feel the depth."
                 : "Depth tilt is off for all wallpapers in Settings → Living Scenes.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
