import SwiftUI

@main
struct AetherApp: App {
    @StateObject private var library = WallpaperLibrary()
    @StateObject private var engine = WallpaperEngine()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .environmentObject(engine)
                .frame(minWidth: 980, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Import Wallpaper…") { library.presentImporter = true }
                    .keyboardShortcut("o")
            }
        }

        Settings {
            SettingsView()
                .environmentObject(engine)
        }
    }
}
