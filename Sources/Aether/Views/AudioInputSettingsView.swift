import SwiftUI

/// Settings → Playback → Sound for Effects: what makes the sound visualiser and other effects move.
struct AudioInputSettingsView: View {
    @ObservedObject private var audio = AudioReactiveMonitor.shared
    @EnvironmentObject private var engine: WallpaperEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if SoundSource.available.count > 1 {
                AetherSegmented("Effects move with", selection: Binding(get: { audio.source }, set: { audio.choose($0) }),
                                options: SoundSource.available) { LocalizedStringKey($0.rawValue) }
                    .fixedSize()
            }
            switch audio.source {
            case .mac:
                Toggle("Let effects move with the sound on this Mac",
                       isOn: Binding(get: { audio.usesMacSound }, set: { audio.setUsesMacSound($0) }))
                Text(audio.status).font(.callout).foregroundStyle(.secondary)
                SettingsNote("Works with music, films and games. Add the Sound Visualizer effect to a wallpaper, or turn on “React to sound” for another effect. Aether turns the sound into a few loudness numbers and drops it at once: nothing is recorded, saved or sent. It listens only while such a wallpaper is playing.")
                SettingsNote("macOS asks for permission the first time. If nothing moves while sound plays, allow Aether Engine in System Settings → Privacy & Security → Screen & System Audio Recording.")
            case .microphone:
                Text(audio.status).foregroundStyle(.secondary)
                if audio.active {
                    Button("Disable Microphone Input") { audio.stop() }
                } else {
                    Button(LocalizedStringKey(audio.requesting ? "Requesting Permission…" : "Enable Microphone Input…")) {
                        Task {
                            await audio.startMicrophone()
                            if engine.isSuspended { audio.stop() }
                        }
                    }
                    .disabled(audio.requesting || engine.isSuspended)
                }
                SettingsNote("Uses the loudness of the room around your Mac. Nothing is recorded, saved or sent. The microphone switches off whenever the animation pauses; turn it on again when you want it.")
            }
        }
    }
}
