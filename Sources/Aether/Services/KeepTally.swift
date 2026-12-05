import Foundation

/// Counts how long each Aether wallpaper has been on a display, so Popular can rank by what
/// people keep (approved plan `Docs/plans/popular-by-keeps.md`, 5 December 2026).
///
/// - Only Aether wallpapers (with a `remoteAsset`); your own imports are never counted.
/// - A wallpaper counts as kept after 24 hours on screen in total (the Mac asleep or the
///   displays off don't count, and the hours needn't be in one go).
/// - It is reported once, and only with Share Anonymous Usage on. Then its entry is cleared.
/// - Stored on this Mac in UserDefaults: wallpaper IDs and seconds, nothing else.
@MainActor
final class KeepTally {
    static let shared = KeepTally()
    static let keptAfter: TimeInterval = 24 * 3600
    static let tallyKey = "Aether.KeepTally.v1"
    static let reportedKey = "Aether.KeepsReported.v1"
    static let interval: TimeInterval = 60

    private var timer: Timer?
    private var sending: Set<UUID> = []
    private weak var engine: WallpaperEngine?
    private weak var library: WallpaperLibrary?
    private weak var system: SystemStateMonitor?

    func start(engine: WallpaperEngine, library: WallpaperLibrary, system: SystemStateMonitor) {
        self.engine = engine; self.library = library; self.system = system
        timer?.invalidate()
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard let engine, let library, system?.isDisplaySleeping != true else { return }
        let showing = Set(engine.assignments.values.map(\.wallpaperID))
            .filter { library.wallpaper(id: $0)?.remoteAsset != nil }
        guard !showing.isEmpty else { return }
        let ready = Self.add(Self.interval, to: showing)
        guard CommunityStore.shared.analyticsEnabled else { return }
        for id in ready where !sending.contains(id) { report(id) }
    }

    private func report(_ id: UUID) {
        sending.insert(id)
        Task {
            defer { sending.remove(id) }
            if await CommunityStore.shared.recordKeep(id) { Self.markReported(id) }
        }
    }

    // MARK: Stored tally (static so tests can use their own UserDefaults)

    /// Adds `seconds` to each wallpaper and returns the ones that have now been kept for a day
    /// and aren't reported yet.
    @discardableResult
    static func add(_ seconds: TimeInterval, to ids: Set<UUID>, defaults: UserDefaults = .standard) -> [UUID] {
        var tally = defaults.dictionary(forKey: tallyKey) as? [String: Double] ?? [:]
        let reported = Set(defaults.stringArray(forKey: reportedKey) ?? [])
        var ready: [UUID] = []
        for id in ids where !reported.contains(id.uuidString) {
            let total = min(keptAfter, (tally[id.uuidString] ?? 0) + max(0, seconds))
            tally[id.uuidString] = total
            if total >= keptAfter { ready.append(id) }
        }
        defaults.set(tally, forKey: tallyKey)
        return ready.sorted { $0.uuidString < $1.uuidString }
    }

    static func markReported(_ id: UUID, defaults: UserDefaults = .standard) {
        var reported = defaults.stringArray(forKey: reportedKey) ?? []
        if !reported.contains(id.uuidString) { reported.append(id.uuidString) }
        defaults.set(reported, forKey: reportedKey)
        var tally = defaults.dictionary(forKey: tallyKey) as? [String: Double] ?? [:]
        tally.removeValue(forKey: id.uuidString)
        defaults.set(tally, forKey: tallyKey)
    }

    static func seconds(for id: UUID, defaults: UserDefaults = .standard) -> TimeInterval {
        (defaults.dictionary(forKey: tallyKey) as? [String: Double])?[id.uuidString] ?? 0
    }

    /// After "Delete My Participation": nothing about keeps stays on this Mac either.
    static func forget(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: tallyKey)
        defaults.removeObject(forKey: reportedKey)
    }
}
