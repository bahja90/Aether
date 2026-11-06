import SwiftUI

@main
struct AetherApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) private var appDelegate
    @StateObject private var library = WallpaperLibrary()
    @StateObject private var engine = WallpaperEngine()
    @StateObject private var displays = DisplayManager()
    @StateObject private var automation = AutomationManager()
    @StateObject private var system = SystemStateMonitor()
    @StateObject private var launchAtLogin = LaunchAtLoginManager()
    @StateObject private var updates = UpdateService()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .environmentObject(engine)
                .environmentObject(displays)
                .environmentObject(automation)
                .environmentObject(system)
                .environmentObject(launchAtLogin)
                .environmentObject(updates)
                .frame(minWidth: library.selection == nil ? 980 : 1_120, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Import Wallpaper…") { library.presentImporter = true }
                    .keyboardShortcut("o")
            }
            CommandMenu("Wallpaper") {
                Button(engine.isManuallyPaused ? "Resume Animation" : "Pause Animation") {
                    engine.isManuallyPaused.toggle()
                    engine.updatePlaybackPolicy(system: system)
                }
                .keyboardShortcut("p", modifiers: [.command, .option])
                .disabled(engine.assignments.isEmpty)
                Button("Stop All Wallpapers") { engine.removeCurrentWallpaper() }
                    .keyboardShortcut(".", modifiers: [.command, .option])
                    .disabled(engine.assignments.isEmpty)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(engine)
                .environmentObject(displays)
                .environmentObject(library)
                .environmentObject(system)
                .environmentObject(launchAtLogin)
                .environmentObject(updates)
        }

        MenuBarExtra("Aether", systemImage: engine.isSuspended ? "pause.circle" : "sparkles") {
            MenuBarView()
                .environmentObject(library)
                .environmentObject(engine)
                .environmentObject(displays)
                .environmentObject(automation)
                .environmentObject(system)
        }
        .menuBarExtraStyle(.menu)
    }
}
