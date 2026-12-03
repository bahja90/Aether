import SwiftUI

/// Settings → Effects: depth, cursor trail and light, the clock, transitions and screen saver mode.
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
                Toggle("3D depth for still wallpapers", isOn: binding(\.depthEnabled))
                Text("Aether works out which parts of a picture are near and far, on this Mac, and the picture shifts gently with your pointer. The first time takes a few seconds per wallpaper. You can turn it off for one wallpaper in its Effects tab.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Depth") }

            Section {
                Toggle("Glowing cursor trail on the desktop", isOn: binding(\.trailEnabled))
                Picker("Trail colours", selection: binding(\.trailStyle)) {
                    ForEach(TrailStyle.allCases) { style in Text(LocalizedStringKey(style.rawValue)).tag(style) }
                }
                .disabled(!engine.livingScene.trailEnabled)
                Toggle("Soft light that follows the pointer", isOn: binding(\.pointerLight))
                Toggle("Also show the trail, light and clock over video wallpapers", isOn: binding(\.effectsOnVideos))
                Text("The trail and light appear only where the wallpaper is visible, never on top of your windows.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Cursor") }

            Section {
                HStack {
                    Toggle("Show a clock on the desktop", isOn: binding(\.clock.isEnabled))
                    Spacer()
                    ClockPresetMenu(clock: binding(\.clock))
                        .fixedSize()
                        .disabled(!engine.livingScene.clock.isEnabled)
                }
                Group {
                    ClockDesignControls(clock: binding(\.clock))
                    if displays.displays.count > 1 {
                        ForEach(displays.displays) { display in
                            Picker(String(localized: "Position on \(display.name)"), selection: placementBinding(for: display.id)) {
                                Text("Same as above").tag(Optional<ClockPlacement>.none)
                                ForEach(ClockPlacement.allCases) { place in
                                    Text(LocalizedStringKey(place.rawValue)).tag(Optional(place))
                                }
                            }
                        }
                    }
                }
                .disabled(!engine.livingScene.clock.isEnabled)
                Text("The clock follows your Mac's language and 12- or 24-hour setting, and stays clear of the menu bar, notch and Dock. With depth on, a character or object in front can overlap it. A wallpaper can have its own clock: open it and choose Effects.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Clock") }

            Section {
                Picker("When the wallpaper changes", selection: transitionBinding) {
                    Text("Switch instantly").tag(Optional<WallpaperTransition>.none)
                    ForEach(WallpaperTransition.allCases) { style in
                        Text(LocalizedStringKey(style.rawValue)).tag(Optional(style))
                    }
                }
                Text("Used for playlists, schedules and every change you make. Transitions are skipped when Reduce Motion is on.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Transitions") }

            Section {
                Toggle("Show the wallpaper over everything when the Mac is idle", isOn: $engine.idleScreen.isEnabled)
                Picker("After", selection: $engine.idleScreen.minutes) {
                    ForEach(IdleScreenSettings.choices, id: \.self) { minutes in
                        Text(minutes == 1 ? String(localized: "1 minute") : String(localized: "\(minutes) minutes")).tag(minutes)
                    }
                }
                .disabled(!engine.idleScreen.isEnabled)
                Button("Try It Now") { engine.showIdleScreenNow() }
                    .disabled(engine.assignments.isEmpty)
                Text("Like a screen saver: your wallpapers, effects and clock fill the screen until you move the pointer or press a key. It doesn't start while a video plays full screen or an app keeps the display awake, and it doesn't replace your Mac's screen saver or display sleep.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Screen Saver Mode") }

            Section {
                Toggle("Lower the frame rate on battery (30 fps)", isOn: binding(\.lowerFrameRateOnBattery))
                Text("Effects pause with your other pause settings and when Reduce Motion is on.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Clear Depth Cache") {
                    Task { await DepthMapService.shared.clearCache() }
                }
                .help("Depth maps are re-created the next time they are needed.")
            }
        }
        .formStyle(.grouped)
    }

    private func placementBinding(for displayID: String) -> Binding<ClockPlacement?> {
        Binding(
            get: { engine.livingScene.clockPlacementByDisplay[displayID] },
            set: { value in
                var settings = engine.livingScene
                settings.clockPlacementByDisplay[displayID] = value
                engine.setLivingScene(settings, library: library, displayManager: displays)
            }
        )
    }

    private var transitionBinding: Binding<WallpaperTransition?> {
        Binding(
            get: { engine.crossfadeEnabled ? engine.transitionStyle : nil },
            set: { value in
                engine.crossfadeEnabled = value != nil
                if let value { engine.transitionStyle = value }
            }
        )
    }
}

/// Per-wallpaper depth switch shown in wallpaper details.
struct LivingDepthToggle: View {
    @EnvironmentObject private var engine: WallpaperEngine
    let wallpaperID: UUID

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("3D depth", isOn: Binding(
                get: { engine.isDepthEnabled(for: wallpaperID) },
                set: { engine.setDepth($0, for: wallpaperID) }
            ))
            .disabled(!engine.livingScene.depthEnabled)
            Text(engine.livingScene.depthEnabled
                 ? "Move the pointer over the preview to feel the depth."
                 : "3D depth is off for all wallpapers in Settings → Effects.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
