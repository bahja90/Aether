import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var engine: WallpaperEngine

    var body: some View {
        Form {
            Section("Performance") {
                Toggle("Pause animated wallpapers on battery", isOn: $engine.pauseOnBattery)
                Toggle("Pause when another app is full screen", isOn: $engine.pauseForFullScreenApps)
                Toggle("Mute wallpaper audio", isOn: $engine.isMuted)
            }
            Section("Current Wallpaper") {
                LabeledContent("Status", value: engine.status)
                Button("Stop Wallpaper") { engine.removeCurrentWallpaper() }
                    .disabled(engine.activeWallpaper == nil)
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(width: 520, height: 300)
    }
}
