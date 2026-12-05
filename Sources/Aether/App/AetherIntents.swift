import AppIntents
import Foundation

/// Gives Apple Shortcuts access to the running app's model objects. Set once at launch.
@MainActor
final class AetherIntentBridge {
    static let shared = AetherIntentBridge()
    weak var library: WallpaperLibrary?
    weak var engine: WallpaperEngine?
    weak var displays: DisplayManager?
    weak var automation: AutomationManager?
    weak var system: SystemStateMonitor?

    func connect(library: WallpaperLibrary, engine: WallpaperEngine, displays: DisplayManager,
                 automation: AutomationManager, system: SystemStateMonitor) {
        self.library = library; self.engine = engine; self.displays = displays
        self.automation = automation; self.system = system
    }

    struct Context {
        let library: WallpaperLibrary, engine: WallpaperEngine, displays: DisplayManager
        let automation: AutomationManager, system: SystemStateMonitor
    }

    func context() throws -> Context {
        guard let library, let engine, let displays, let automation, let system else { throw AetherIntentError.notReady }
        return Context(library: library, engine: engine, displays: displays, automation: automation, system: system)
    }
}

enum AetherIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notReady, noWallpaper, unavailable
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notReady: "Aether Engine is still starting. Try again in a moment."
        case .noWallpaper: "There is no other wallpaper to switch to."
        case .unavailable: "That wallpaper is not downloaded yet. Download it in Aether Engine first."
        }
    }
}

// MARK: - Wallpapers as Shortcuts entities

struct WallpaperEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Wallpaper"
    static var defaultQuery = WallpaperEntityQuery()
    let id: UUID
    let title: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct WallpaperEntityQuery: EntityQuery, EntityStringQuery {
    @MainActor
    private func playable() -> [WallpaperEntity] {
        (AetherIntentBridge.shared.library?.wallpapers ?? [])
            .filter { $0.playableURL != nil }
            .map { WallpaperEntity(id: $0.id, title: $0.title) }
    }

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [WallpaperEntity] {
        playable().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [WallpaperEntity] {
        playable().filter { $0.title.localizedCaseInsensitiveContains(string) }
    }

    @MainActor
    func suggestedEntities() async throws -> [WallpaperEntity] { playable() }
}

// MARK: - Actions

struct NextWallpaperIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Wallpaper"
    static var description = IntentDescription("Switches to the next wallpaper in the active playlist, your favorites, or your downloaded wallpapers.")

    @MainActor
    func perform() async throws -> some IntentResult {
        let c = try AetherIntentBridge.shared.context()
        guard c.automation.skip(.next, library: c.library, engine: c.engine, displayManager: c.displays) else {
            throw AetherIntentError.noWallpaper
        }
        return .result()
    }
}

struct PreviousWallpaperIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous Wallpaper"
    static var description = IntentDescription("Goes back to the wallpaper shown before.")

    @MainActor
    func perform() async throws -> some IntentResult {
        let c = try AetherIntentBridge.shared.context()
        guard c.automation.skip(.previous, library: c.library, engine: c.engine, displayManager: c.displays) else {
            throw AetherIntentError.noWallpaper
        }
        return .result()
    }
}

struct SetAnimationPausedIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause or Resume Animation"
    static var description = IntentDescription("Pauses or resumes animated wallpapers. Power-saving pauses still apply.")

    @Parameter(title: "Paused", default: true)
    var paused: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        let c = try AetherIntentBridge.shared.context()
        c.engine.isManuallyPaused = paused
        c.engine.updatePlaybackPolicy(system: c.system)
        return .result()
    }
}

enum PauseLengthOption: String, AppEnum {
    case oneHour, untilTomorrow, untilNextLogin
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Pause Length"
    static var caseDisplayRepresentations: [PauseLengthOption: DisplayRepresentation] = [
        .oneHour: "1 hour", .untilTomorrow: "Until tomorrow morning", .untilNextLogin: "Until next login"
    ]
    var duration: PauseDuration { PauseDuration(rawValue: rawValue) ?? .oneHour }
}

struct PauseForIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause Animation For a While"
    static var description = IntentDescription("Pauses animated wallpapers and resumes them automatically.")

    @Parameter(title: "Length", default: .oneHour)
    var length: PauseLengthOption

    @MainActor
    func perform() async throws -> some IntentResult {
        let c = try AetherIntentBridge.shared.context()
        c.engine.pause(for: length.duration, system: c.system)
        return .result()
    }
}

struct UndoWallpaperChangeIntent: AppIntent {
    static var title: LocalizedStringResource = "Undo Wallpaper Change"
    static var description = IntentDescription("Puts back the wallpapers that were showing before the last change.")

    @MainActor
    func perform() async throws -> some IntentResult {
        let c = try AetherIntentBridge.shared.context()
        guard c.engine.undoLastChange(library: c.library, displayManager: c.displays) else { throw AetherIntentError.noWallpaper }
        return .result()
    }
}

struct SetWallpaperIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Wallpaper"
    static var description = IntentDescription("Applies a downloaded wallpaper to every display.")

    @Parameter(title: "Wallpaper")
    var wallpaper: WallpaperEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        let c = try AetherIntentBridge.shared.context()
        guard let item = c.library.wallpaper(id: wallpaper.id), item.playableURL != nil else { throw AetherIntentError.unavailable }
        for display in c.displays.displays {
            c.engine.apply(item, to: display, scalingMode: c.engine.assignments[display.id]?.scalingMode ?? .fill,
                           displayManager: c.displays, byUser: true)
        }
        return .result()
    }
}

// MARK: - Focus filter

/// System Settings → Focus → (a Focus) → Focus Filters → Aether Engine. While the Focus is on,
/// Aether shows the chosen wallpaper (and can pause animation); when it ends, the previous
/// wallpapers come back.
struct AetherFocusFilter: SetFocusFilterIntent {
    static var title: LocalizedStringResource = "Set Aether Wallpaper"
    static var description = IntentDescription("Shows a wallpaper while this Focus is on, and puts the previous one back afterwards.")

    @Parameter(title: "Wallpaper")
    var wallpaper: WallpaperEntity?

    @Parameter(title: "Pause animation", default: false)
    var pauseAnimation: Bool

    /// Playlists and Time of Day that paused because you chose a wallpaper yourself start
    /// changing wallpapers again when this Focus turns on (0.64).
    @Parameter(title: "Resume paused playlists", default: false)
    var resumePlaylists: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(wallpaper?.title ?? String(localized: "Keep the current wallpaper"))",
                              subtitle: pauseAnimation ? "Animation paused" : nil)
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let c = try AetherIntentBridge.shared.context()
        // The system runs the filter again with empty values when the Focus ends.
        if let wallpaper, let item = c.library.wallpaper(id: wallpaper.id), item.playableURL != nil {
            c.engine.applyForFocus(item, displayManager: c.displays)
        } else {
            c.engine.endFocus(library: c.library, displayManager: c.displays)
        }
        if resumePlaylists, c.automation.isAutomationPaused {
            c.automation.resume()
            c.automation.tick(library: c.library, engine: c.engine, displayManager: c.displays)
        }
        if c.engine.isManuallyPaused != pauseAnimation {
            c.engine.isManuallyPaused = pauseAnimation
            c.engine.updatePlaybackPolicy(system: c.system)
        }
        return .result()
    }
}

struct AetherShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextWallpaperIntent(),
                    phrases: ["Next wallpaper in \(.applicationName)", "Change wallpaper with \(.applicationName)"],
                    shortTitle: "Next Wallpaper", systemImageName: "forward.fill")
        AppShortcut(intent: PreviousWallpaperIntent(),
                    phrases: ["Previous wallpaper in \(.applicationName)"],
                    shortTitle: "Previous Wallpaper", systemImageName: "backward.fill")
        AppShortcut(intent: SetAnimationPausedIntent(),
                    phrases: ["Pause \(.applicationName)", "Pause wallpaper animation in \(.applicationName)"],
                    shortTitle: "Pause Animation", systemImageName: "pause.fill")
        AppShortcut(intent: PauseForIntent(),
                    phrases: ["Pause \(.applicationName) for a while"],
                    shortTitle: "Pause For a While", systemImageName: "pause.circle")
        AppShortcut(intent: SetWallpaperIntent(),
                    phrases: ["Set wallpaper with \(.applicationName)"],
                    shortTitle: "Set Wallpaper", systemImageName: "photo.on.rectangle")
    }
}
