import SwiftUI

struct AudioInputSettingsView: View {
    @ObservedObject private var audio = AudioReactiveMonitor.shared
    @EnvironmentObject private var engine: WallpaperEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(audio.status).foregroundStyle(.secondary)
            Text("Optional microphone loudness drives reactive scene layers. Audio is never recorded, saved or uploaded. This is not system-audio capture. Input switches off on automatic/manual playback suspension; enable it again when ready.")
                .font(.caption).foregroundStyle(.secondary)
            if audio.active {
                Button("Disable Microphone Input") { audio.stop() }
            } else {
                Button(LocalizedStringKey(audio.requesting ? "Requesting Permission…" : "Enable Microphone Input…")) {
                    Task {
                        await audio.start()
                        if engine.isSuspended { audio.stop() }
                    }
                }
                .disabled(audio.requesting || engine.isSuspended)
            }
        }
    }
}
