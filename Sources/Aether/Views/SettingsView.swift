import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager

    var body: some View {
        Form {
            Section("Performance") {
                Toggle("Pause animated wallpapers on battery", isOn: $engine.pauseOnBattery)
                Toggle("Pause when another app is full screen", isOn: $engine.pauseForFullScreenApps)
                Toggle("Mute wallpaper audio", isOn: $engine.isMuted)
            }
            Section("Current Wallpaper") {
                LabeledContent("Status", value: engine.status)
                LabeledContent("Connected displays", value: "\(displays.displays.count)")
                Button("Stop Wallpaper") { engine.removeCurrentWallpaper() }
                    .disabled(engine.assignments.isEmpty)
            }
            Section("About") {
                LabeledContent("Version", value: version)
                LabeledContent("Architecture", value: "Apple Silicon")
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(width: 520, height: 360)
    }

    private var version: String {
        let marketing = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Local"
        return "\(marketing) (\(build))"
    }
}
