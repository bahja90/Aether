import Foundation

/// Runs once at every launch, before the window or the wallpapers start, and lets an updated app
/// repair itself (0.65, Docs/plans/update-safety.md).
///
/// - Tells a fresh install, a launch of the same version and an update apart, by the version and
///   build that last ran (`Aether.LastRunVersion`, `Aether.LastRunBuild`). Versions up to 0.64.16
///   never wrote them; existing Aether data then means "updated from 0.64 or earlier".
/// - Runs numbered migration steps once, in order (`Aether.MigrationLevel`). A step that fails
///   keeps the old data, is recorded in diagnostics and is tried again at the next launch; launch
///   continues either way.
/// - After an update, runs the repairs (the login item; the widget is refreshed at every launch
///   by `WidgetBridge.republish()`).
/// - Records the new version and build only after every step succeeded.
///
/// No network, no environment variables, no remote switches: reviewers and users run the same
/// code (guideline 5.6). Nothing here reads the keychain (#37).
@MainActor
struct UpdateCoordinator {
    static let lastRunVersionKey = "Aether.LastRunVersion"
    static let lastRunBuildKey = "Aether.LastRunBuild"
    static let migrationLevelKey = "Aether.MigrationLevel"
    static let lastFailureKey = "Aether.MigrationFailure"

    enum LaunchKind: Equatable {
        case freshInstall
        case sameVersion
        /// `version` is nil when the earlier version predates 0.65 (it recorded nothing).
        case update(fromVersion: String?, fromBuild: String?)
    }

    struct Step {
        let level: Int
        let name: String
        let run: () throws -> Void
    }

    struct Outcome: Equatable {
        var kind: LaunchKind
        var completedLevels: [Int] = []
        var failedLevel: Int?
        var repaired = false
    }

    let defaults: UserDefaults
    let version: String
    let build: String
    let steps: [Step]
    /// True when this Mac already has Aether data (a library file or finished onboarding).
    let hasExistingData: () -> Bool
    let repairs: () -> Void
    let log: (String) -> Void

    var latestLevel: Int { steps.map(\.level).max() ?? 0 }

    func launchKind() -> LaunchKind {
        let lastVersion = defaults.string(forKey: Self.lastRunVersionKey)
        let lastBuild = defaults.string(forKey: Self.lastRunBuildKey)
        guard let lastVersion else {
            return hasExistingData() ? .update(fromVersion: nil, fromBuild: nil) : .freshInstall
        }
        return lastVersion == version && lastBuild == build
            ? .sameVersion : .update(fromVersion: lastVersion, fromBuild: lastBuild)
    }

    @discardableResult
    func run() -> Outcome {
        var outcome = Outcome(kind: launchKind())
        if outcome.kind == .freshInstall {
            // Nothing to migrate: a new install starts with today's formats.
            defaults.set(latestLevel, forKey: Self.migrationLevelKey)
        } else {
            let done = defaults.integer(forKey: Self.migrationLevelKey)
            for step in steps.sorted(by: { $0.level < $1.level }) where step.level > done {
                do {
                    try step.run()
                    defaults.set(step.level, forKey: Self.migrationLevelKey)
                    outcome.completedLevels.append(step.level)
                    log("Migration \(step.level) (\(step.name)) finished")
                } catch {
                    // Later steps may depend on this one: stop here and retry at the next launch.
                    outcome.failedLevel = step.level
                    defaults.set("\(step.level) \(step.name): \(error.localizedDescription)", forKey: Self.lastFailureKey)
                    log("Migration \(step.level) (\(step.name)) failed; it runs again at the next launch")
                    break
                }
            }
            if outcome.failedLevel == nil { defaults.removeObject(forKey: Self.lastFailureKey) }
        }
        if case .update(let fromVersion, let fromBuild) = outcome.kind {
            repairs()
            outcome.repaired = true
            log("Updated from \(fromVersion ?? "0.64 or earlier") (\(fromBuild ?? "?")) to \(version) (\(build))")
        }
        if outcome.failedLevel == nil {
            defaults.set(version, forKey: Self.lastRunVersionKey)
            defaults.set(build, forKey: Self.lastRunBuildKey)
        }
        return outcome
    }
}

extension UpdateCoordinator {
    /// The migration steps, oldest first. Add a step for every change to saved data (see
    /// Docs/modules/saved-data.md); never renumber or remove one. A step must be safe to run
    /// twice and must back up the library or playlists (`BackupService`) before changing them.
    static func standardSteps(defaults: UserDefaults, launchAtLogin: LaunchAtLoginManager) -> [Step] {
        [
            // 0.65: remember whether the person turned on launch at login (macOS's status was the
            // only record before), so a later update can put a lost login item back.
            Step(level: 1, name: "Record launch at login") {
                if launchAtLogin.isWanted == nil { launchAtLogin.repairAfterUpdate() }
            },
            // 0.64.x saved the last page; pages always start on Discover now.
            Step(level: 2, name: "Forget the saved page") {
                defaults.removeObject(forKey: "Aether.LastSection")
            }
        ]
    }

    static func live(launchAtLogin: LaunchAtLoginManager, defaults: UserDefaults = .standard) -> UpdateCoordinator {
        let info = Bundle.main.infoDictionary ?? [:]
        return UpdateCoordinator(
            defaults: defaults,
            version: info["CFBundleShortVersionString"] as? String ?? "0",
            build: info["CFBundleVersion"] as? String ?? "0",
            steps: standardSteps(defaults: defaults, launchAtLogin: launchAtLogin),
            hasExistingData: {
                defaults.object(forKey: "Aether.CompletedOnboarding") != nil
                    || FileManager.default.fileExists(atPath: AppDataLocation.supportFolder
                        .appendingPathComponent("Library.json").path)
            },
            repairs: { launchAtLogin.repairAfterUpdate() },
            log: { message in Task { await DiagnosticsService.shared.record(message) } }
        )
    }
}
