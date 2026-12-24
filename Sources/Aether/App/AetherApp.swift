import SwiftUI

@main
struct AetherApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) private var appDelegate
    // The objects that run the desktop belong to the app, not to a window, so they start at
    // login even when macOS reopens no window (see AppServices).
    private let services = AppServices.shared
    private var preferences: AppPreferences { services.preferences }
    private var library: WallpaperLibrary { services.library }
    private var engine: WallpaperEngine { services.engine }
    private var displays: DisplayManager { services.displays }
    private var automation: AutomationManager { services.automation }
    private var system: SystemStateMonitor { services.system }
    private var launchAtLogin: LaunchAtLoginManager { services.launchAtLogin }

    init() {
        // Right-to-left languages mirror the whole window (#42); before the first window opens.
        AppLanguage.registerLayoutDirection()
    }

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
                .aetherLayoutDirection()
                .frame(minWidth: AppLayout.minimumWindowWidth, minHeight: AppLayout.minimumWindowHeight)
                // Normally already started at launch by AppLifecycleDelegate; this only matters
                // if SwiftUI shows the window first.
                .task { AppServices.shared.start() }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            WallpaperCommands(library: library, engine: engine, system: system, displays: displays, automation: automation)
        }

        Window("Report a Problem", id: "report-problem") {
            ReportProblemView()
                .aetherLayoutDirection()
                .environmentObject(preferences)
                .environmentObject(engine)
                .environmentObject(displays)
                .environmentObject(library)
        }
        .windowResizability(.contentSize)

        Window("Measure Performance", id: "performance-check") {
            PerformanceCheckView()
                .aetherLayoutDirection()
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView()
                .aetherLayoutDirection()
                .environmentObject(automation)
                .environmentObject(preferences)
                .environmentObject(engine)
                .environmentObject(displays)
                .environmentObject(library)
                .environmentObject(system)
                .environmentObject(launchAtLogin)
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
        // Menu commands exist from launch, also when Aether starts at login with no window, so
        // the Dock icon and the menu-bar icon can always open the main window.
        let open = openWindow
        let _ = MainActor.assumeIsolated {
            MainWindowCoordinator.shared.setLaunchOpener { open(id: "aether-main") }
        }
        // One main window: File and Window bring it back instead of making a second copy.
        CommandGroup(replacing: .newItem) {
            Button("Open Aether Window") { MainWindowCoordinator.shared.show() }.keyboardShortcut("n")
        }
        CommandGroup(before: .windowList) {
            Button("Aether") { MainWindowCoordinator.shared.show() }.keyboardShortcut("0")
            Divider()
        }
        CommandGroup(after: .newItem) {
            Button("Import Wallpaper…") { library.presentImporter = true }.keyboardShortcut("o")
            Button("Import Wallpaper Folder…") { Task { await WallpaperEngineImport.run(library: library) } }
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
            Button("Your Art (for Artists)…") { NSWorkspace.shared.open(AetherLinks.artistPage) }
            Button("Release Notes") { NSWorkspace.shared.open(AetherLinks.releaseNotes(for: WhatsNew.currentVersion)) }
            Button("Aether Support") { NSWorkspace.shared.open(AetherLinks.support) }
            Button("Privacy Policy") { NSWorkspace.shared.open(AetherLinks.privacyPolicy) }
            Button("Report a Problem…") { openWindow(id: "report-problem") }
            Button("Measure Performance…") { showPerformanceCheck() }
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
            Button("Check for New Wallpapers") { Task { await library.refreshCatalog() } }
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
            Button(LocalizedStringKey(engine.isManuallyPaused ? "Resume Animation" : "Pause Animation")) {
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
    /// The check reopens its window with the result if the person closed it while it ran.
    @MainActor private func showPerformanceCheck() {
        let open = openWindow
        PerformanceCheck.shared.presentWindow = { open(id: "performance-check") }
        open(id: "performance-check")
    }
}

