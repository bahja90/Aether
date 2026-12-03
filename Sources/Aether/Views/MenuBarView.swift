import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var library: WallpaperLibrary
    @EnvironmentObject private var engine: WallpaperEngine
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var automation: AutomationManager
    @EnvironmentObject private var system: SystemStateMonitor

    var body: some View {
        Text(engine.status)
        if let reason = engine.suspensionReason {
            Label("Paused: \(reason)", systemImage: "pause.circle")
        }
        Divider()
        Menu("Apply Wallpaper") {
            ForEach(library.wallpapers.filter { $0.playableURL != nil }.prefix(12)) { wallpaper in
                Button(wallpaper.title) {
                    guard let display = displays.displays.first else { return }
                    engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displays)
                }
            }
            if library.wallpapers.allSatisfy({ $0.playableURL == nil }) {
                Text("Import a wallpaper in Aether Engine")
            }
        }
        let favorites = library.wallpapers.filter { $0.isFavorite && $0.playableURL != nil }
        if !favorites.isEmpty {
            Menu("Favorites") {
                ForEach(favorites.prefix(20)) { wallpaper in
                    Button(wallpaper.title) {
                        guard let display = displays.displays.first else { return }
                        engine.apply(wallpaper, to: display, scalingMode: .fill, displayManager: displays)
                    }
                }
            }
        }
        Menu("Playlist") {
            ForEach(automation.playlists) { playlist in
                Button(playlist.name) { automation.activate(playlist) }
            }
            if automation.activePlaylistID != nil {
                Divider()
                Button("Stop Playlist") { automation.stop() }
            }
        }
        Menu("Quality") {
            ForEach(PerformanceMode.allCases) { mode in
                Button {
                    engine.performanceMode = mode
                } label: {
                    if engine.performanceMode == mode {
                        Label(mode.rawValue, systemImage: "checkmark")
                    } else {
                        Text(mode.rawValue)
                    }
                }
            }
        }
        Divider()
        Button(engine.isManuallyPaused ? "Resume Animation" : "Pause Animation") {
            engine.isManuallyPaused.toggle()
            engine.updatePlaybackPolicy(system: system)
        }
        .disabled(engine.assignments.isEmpty)
        Button("Show Wallpaper Over Everything") { engine.showIdleScreenNow() }
            .disabled(engine.assignments.isEmpty)
        Button("Open Aether Engine") {
            MainWindowCoordinator.shared.show()
        }
        Button("Stop All Wallpapers") { engine.removeCurrentWallpaper() }
            .disabled(engine.assignments.isEmpty)
        Divider()
        Button("Quit Aether Engine") { NSApp.terminate(nil) }
    }
}
