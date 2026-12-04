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
                    engine.restoreTimedPause(system: system)
                    library.removeStalePartialDownloads()
                    // The calendar line under the clock, only if it is on and access was already given.
                    if engine.livingScene.clock.showsNextEvent, NextEventProvider.currentAccess() == .allowed {
                        await NextEventProvider.shared.start()
                    }
                    let perform: (HotKeyManager.Action) -> Void = { [library, engine, displays, automation, system] action in
                        switch action {
                        case .next: automation.skip(.next, library: library, engine: engine, displayManager: displays)
                        case .previous: automation.skip(.previous, library: library, engine: engine, displayManager: displays)
                        case .pause:
                            engine.isManuallyPaused.toggle()
                            engine.updatePlaybackPolicy(system: system)
                        }
                    }
                    HotKeyManager.shared.start(handler: perform)
                    // The desktop widget's Next and Pause buttons.
                    WidgetBridge.shared.start(perform)
                    CloudSyncService.shared.connect(library: library, automation: automation, engine: engine, displays: displays)
                    if preferences.autoCleanDownloads {
                        let lastUsed = Dictionary(engine.history.map { ($0.assignment.wallpaperID, $0.date) },
                                                  uniquingKeysWith: { max($0, $1) })
                        let unused = library.unusedCatalogDownloads(applied: Set(engine.assignments.values.map(\.wallpaperID)).union(automation.playlists.flatMap(\.wallpaperIDs)),
                                                                    lastUsed: lastUsed, olderThanDays: 30)
                        library.removeDownloads(unused)
                    }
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

        Window("Report a Problem", id: "report-problem") {
            ReportProblemView()
                .environmentObject(preferences)
                .environmentObject(engine)
                .environmentObject(displays)
                .environmentObject(library)
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView()
                .environmentObject(automation)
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
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var library: WallpaperLibrary
    @ObservedObject var engine: WallpaperEngine
    let system: SystemStateMonitor
    let displays: DisplayManager
    let automation: AutomationManager

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Import Wallpaper…") { library.presentImporter = true }.keyboardShortcut("o")
            Button("Import from Wallpaper Engine…") { Task { await WallpaperEngineImport.run(library: library) } }
        }
        CommandGroup(replacing: .help) {
            Button("Welcome to Aether") {
                MainWindowCoordinator.shared.show()
                UserDefaults.standard.set(false, forKey: "Aether.CompletedOnboarding")
            }
            Button("What’s New in Aether") {
                MainWindowCoordinator.shared.show()
                UserDefaults.standard.set("", forKey: WhatsNew.lastSeenKey)
            }
            Divider()
            Button("Submit Your Art…") { NSWorkspace.shared.open(AetherLinks.submitArt) }
            Button("Release Notes") { NSWorkspace.shared.open(AetherLinks.releaseNotes(for: WhatsNew.currentVersion)) }
            Button("Aether Support") { NSWorkspace.shared.open(AetherLinks.support) }
            Button("Report a Problem…") { openWindow(id: "report-problem") }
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
            Button("Quick Look") { library.quickLook = library.selection }
                .keyboardShortcut("y")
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
            Menu("Pause For") {
                ForEach(PauseDuration.allCases) { duration in
                    Button(duration.title) { engine.pause(for: duration, system: system) }
                }
            }
            .disabled(engine.assignments.isEmpty)
            Button("Undo Wallpaper Change") { engine.undoLastChange(library: library, displayManager: displays) }
                .keyboardShortcut("z", modifiers: [.command, .option])
                .disabled(!engine.canUndo && engine.trial == nil)
            Button("Show Wallpaper Over Everything") { engine.showIdleScreenNow() }
                .disabled(engine.assignments.isEmpty)
                .help("Screen saver mode: move the pointer or press a key to return.")
            Button("Stop All Wallpapers") { engine.removeCurrentWallpaper() }
                .keyboardShortcut(".", modifiers: [.command, .option])
                .disabled(engine.assignments.isEmpty)
        }
    }
}

