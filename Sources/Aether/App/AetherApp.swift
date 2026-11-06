import SwiftUI

@main
struct AetherApp: App {
    @StateObject private var library = WallpaperLibrary()
    @StateObject private var engine = WallpaperEngine()
    @StateObject private var displays = DisplayManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .environmentObject(engine)
                .environmentObject(displays)
                .frame(minWidth: 980, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Import Wallpaper…") { library.presentImporter = true }
                    .keyboardShortcut("o")
            }
            CommandMenu("Wallpaper") {
                Button("Stop All Wallpapers") { engine.removeCurrentWallpaper() }
                    .keyboardShortcut(".", modifiers: [.command, .option])
                    .disabled(engine.assignments.isEmpty)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(engine)
                .environmentObject(displays)
        }
    }
}
