import AppKit
import Combine

/// Saved setups and rules for apps (0.67): which wallpapers belong together, and what happens
/// while a chosen app is open or in front.
///
/// macOS tells every app which apps are running; that needs no permission. The names stay on this
/// Mac and are used only to compare with the rules the person made.
@MainActor
final class DesktopRules: ObservableObject {
    static let setupsKey = "Aether.DisplaySetups.v1"
    static let rulesKey = "Aether.AppRules.v1"

    @Published private(set) var setups: [WallpaperSetup] = []
    @Published private(set) var rules: [AppRule] = []
    /// The rule that is doing something right now, for the page and the menu bar.
    @Published private(set) var activeRule: AppRule?

    private let defaults: UserDefaults
    private weak var library: WallpaperLibrary?
    private weak var engine: WallpaperEngine?
    private weak var displays: DisplayManager?
    private weak var system: SystemStateMonitor?
    private var observers: [NSObjectProtocol] = []
    private var focusSubscription: AnyCancellable?
    private var pendingCheck: Task<Void, Never>?
    private var shownTarget: [String: DisplayAssignment]?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        setups = Self.load([Lossy<WallpaperSetup>].self, key: Self.setupsKey, from: defaults)
            .compactMap { $0.value?.checked }.prefixArray(WallpaperSetup.limit)
        rules = Self.load([Lossy<AppRule>].self, key: Self.rulesKey, from: defaults)
            .compactMap { $0.value?.checked }.prefixArray(AppRule.limit)
    }

    /// Entries this version doesn't know (from a newer one) are skipped, not fatal for the rest.
    private struct Lossy<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    private static func load<T: Decodable>(_ type: [T].Type, key: String, from defaults: UserDefaults) -> [T] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) } ?? []
    }

    func start(library: WallpaperLibrary, engine: WallpaperEngine, displays: DisplayManager, system: SystemStateMonitor) {
        guard self.engine == nil else { return }
        self.library = library; self.engine = engine; self.displays = displays; self.system = system
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkSoon() }
            })
        }
        focusSubscription = engine.focusEnded.sink { [weak self] in self?.checkSoon() }
        check()
    }

    // MARK: Saved setups

    /// Saves what the displays show now. A setup with the same name is replaced.
    @discardableResult
    func saveSetup(named name: String, assignments: [String: DisplayAssignment]) -> Bool {
        guard var setup = WallpaperSetup(name: name, assignments: assignments).checked else { return false }
        if let index = setups.firstIndex(where: { $0.name.localizedCaseInsensitiveCompare(setup.name) == .orderedSame }) {
            setup.id = setups[index].id
            setups[index] = setup
        } else {
            guard setups.count < WallpaperSetup.limit else { return false }
            setups.append(setup)
        }
        save()
        return true
    }

    func deleteSetup(_ setup: WallpaperSetup) {
        setups.removeAll { $0.id == setup.id }
        save()
        checkSoon()
    }

    // MARK: Rules

    func saveRule(_ rule: AppRule) {
        guard let rule = rule.checked else { return }
        if let index = rules.firstIndex(where: { $0.id == rule.id }) { rules[index] = rule }
        else if rules.count < AppRule.limit { rules.append(rule) }
        save()
        checkSoon()
    }

    func deleteRule(_ rule: AppRule) {
        rules.removeAll { $0.id == rule.id }
        save()
        checkSoon()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(setups) { defaults.set(data, forKey: Self.setupsKey) }
        if let data = try? JSONEncoder().encode(rules) { defaults.set(data, forKey: Self.rulesKey) }
    }

    // MARK: Following the apps

    /// Switching through apps quickly (⌘Tab) changes nothing until one stays.
    private func checkSoon() {
        pendingCheck?.cancel()
        pendingCheck = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            self?.check()
        }
    }

    private func check() {
        guard let engine, let library, let displays, let system else { return }
        let running = Set(NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }.compactMap(\.bundleIdentifier))
        let decision = AppRulePolicy.decide(rules, running: running,
                                            front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        engine.setPausedForApp(decision.pause != nil, system: system)
        // A Focus filter's wallpaper goes first; the rule follows when the Focus ends.
        let target = engine.isFocusActive ? nil : decision.show.flatMap { self.target(of: $0, library: library, displays: displays) }
        if let target {
            if target != shownTarget || !engine.isAppRuleShowing {
                engine.showForApp(target, library: library, displayManager: displays)
            }
        } else if shownTarget != nil {
            engine.endAppRule(library: library, displayManager: displays)
        }
        shownTarget = target
        let active = target != nil ? decision.show : decision.pause
        if active != activeRule { activeRule = active }
    }

    /// What a rule shows on the displays connected now; nil when its wallpaper or setup is gone.
    func target(of rule: AppRule, library: WallpaperLibrary, displays: DisplayManager) -> [String: DisplayAssignment]? {
        var result: [String: DisplayAssignment] = [:]
        switch rule.action {
        case .pause: return nil
        case .wallpaper:
            guard let wallpaper = rule.wallpaperID.flatMap({ library.wallpaper(id: $0) }), wallpaper.playableURL != nil else { return nil }
            for display in displays.displays {
                result[display.id] = DisplayAssignment(displayID: display.id, wallpaperID: wallpaper.id, scalingMode: .fill,
                                                       playbackRate: wallpaper.effectivePlaybackRate)
            }
        case .setup:
            guard let setup = setups.first(where: { $0.id == rule.setupID }) else { return nil }
            for display in displays.displays {
                guard let saved = setup.assignments[display.id],
                      library.wallpaper(id: saved.wallpaperID)?.playableURL != nil else { continue }
                result[display.id] = saved
            }
        }
        return result.isEmpty ? nil : result
    }

    deinit {
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }
}

private extension Array {
    func prefixArray(_ count: Int) -> [Element] { Array(prefix(count)) }
}
