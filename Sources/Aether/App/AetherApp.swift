import SwiftUI

@main
struct AetherApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) private var appDelegate
    @State private var library = WallpaperLibrary(storageDirectory: LayoutCaptureRunner.storageDirectory)
    @State private var engine = WallpaperEngine()
    @State private var displays = DisplayManager()
    @State private var automation = AutomationManager()
    @State private var system = SystemStateMonitor()
    @State private var launchAtLogin = LaunchAtLoginManager()
    @State private var updates = UpdateService()
    // Keep preference notifications in the window views, outside Scene rebuilding.
    @State private var preferences = AppPreferences()
    @State private var statusItem: StatusItemController?

    var body: some Scene {
        WindowGroup("Aether Engine", id: "aether-main") {
            ContentView()
                .environmentObject(preferences)
                .environmentObject(library)
                .environmentObject(engine)
                .environmentObject(displays)
                .environmentObject(automation)
                .environmentObject(system)
                .environmentObject(launchAtLogin)
                .environmentObject(updates)
                .frame(minWidth: AppLayout.minimumWindowWidth, minHeight: AppLayout.minimumWindowHeight)
                .task { await PurchaseStore.shared.start() }
                .task {
                    if statusItem == nil {
                        statusItem = StatusItemController(preferences: preferences, engine: engine,
                            library: library, displays: displays, system: system, automation: automation)
                    }
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            WallpaperCommands(library: library, engine: engine, system: system)
        }

        Settings {
            SettingsView()
                .environmentObject(preferences)
                .environmentObject(engine)
                .environmentObject(displays)
                .environmentObject(library)
                .environmentObject(system)
                .environmentObject(launchAtLogin)
                .environmentObject(updates)
        }

    }
}

private struct WallpaperCommands: Commands {
    @ObservedObject var library: WallpaperLibrary
    @ObservedObject var engine: WallpaperEngine
    let system: SystemStateMonitor

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Import Wallpaper…") { library.presentImporter = true }.keyboardShortcut("o")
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
}

