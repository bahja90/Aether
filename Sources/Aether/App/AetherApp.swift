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
                    AetherIntentBridge.shared.connect(library: library, engine: engine, displays: displays,
                                                      automation: automation, system: system)
                    if statusItem == nil {
                        statusItem = StatusItemController(preferences: preferences, engine: engine,
                            library: library, displays: displays, system: system, automation: automation)
                    }
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            WallpaperCommands(library: library, engine: engine, system: system, displays: displays, automation: automation)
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
    let displays: DisplayManager
    let automation: AutomationManager

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Import Wallpaper…") { library.presentImporter = true }.keyboardShortcut("o")
        }
        CommandMenu("Wallpaper") {
            Button("Next Wallpaper") {
                automation.skip(.next, library: library, engine: engine, displayManager: displays)
            }
            .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
            Button("Previous Wallpaper") {
                automation.skip(.previous, library: library, engine: engine, displayManager: displays)
            }
            .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            .disabled(engine.history.isEmpty)
            Divider()
            Button("Refresh Catalog") { Task { await library.refreshCatalog() } }
                .keyboardShortcut("r")
                .disabled(library.isRefreshingCatalog)
            Button(library.selection?.isFavorite == true ? "Remove from Favorites" : "Add to Favorites") {
                if let selected = library.selection { library.toggleFavorite(selected) }
            }
            .keyboardShortcut("l")
            .disabled(library.selection == nil)
            Button("Close Wallpaper Details") { library.selection = nil }
                .keyboardShortcut("w", modifiers: [.command, .shift])
                .disabled(library.selection == nil)
            Divider()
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

