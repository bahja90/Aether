import Foundation
import StoreKit

/// Asks for an App Store rating at a good moment: only after someone has applied wallpapers
/// several times over at least three days, and at most once per app version. Apple decides
/// whether the dialog actually appears (it is shown at most three times a year).
enum ReviewPrompt {
    static let appliesKey = "Aether.Review.Applies"
    static let firstUseKey = "Aether.Review.FirstUse"
    static let promptedVersionKey = "Aether.Review.PromptedVersion"
    static let requiredApplies = 6
    static let requiredDays: TimeInterval = 3 * 86_400

    static func shouldPrompt(applies: Int, firstUse: Date, now: Date, promptedVersion: String?, version: String) -> Bool {
        applies >= requiredApplies && now.timeIntervalSince(firstUse) >= requiredDays && promptedVersion != version
    }

    @MainActor
    static func noteApply(defaults: UserDefaults = .standard, now: Date = Date()) {
        let applies = defaults.integer(forKey: appliesKey) + 1
        defaults.set(applies, forKey: appliesKey)
        if defaults.object(forKey: firstUseKey) == nil { defaults.set(now, forKey: firstUseKey) }
        let firstUse = defaults.object(forKey: firstUseKey) as? Date ?? now
        let version = WhatsNew.currentVersion
        guard shouldPrompt(applies: applies, firstUse: firstUse, now: now,
                           promptedVersion: defaults.string(forKey: promptedVersionKey), version: version),
              !LayoutCaptureRunner.isActive else { return }
        defaults.set(version, forKey: promptedVersionKey)
        SKStoreReviewController.requestReview()
    }
}

/// Shuffle that avoids the last few wallpapers it picked, so rotation feels varied.
struct ShuffleMemory: Equatable {
    var recent: [UUID] = []
    var size = 10

    /// Picks from `available`, skipping recent picks and the current wallpaper when possible.
    mutating func pick(from available: [Wallpaper], current: UUID?, using random: (Int) -> Int = { Int.random(in: 0..<$0) }) -> Wallpaper? {
        guard !available.isEmpty else { return nil }
        // Never remember more than half the pool, or a small playlist would run out of choices.
        let window = min(size, max(0, available.count / 2))
        let avoid = Set(recent.suffix(window)).union(current.map { [$0] } ?? [])
        var pool = available.filter { !avoid.contains($0.id) }
        if pool.isEmpty { pool = available.filter { $0.id != current } }
        if pool.isEmpty { pool = available }
        let choice = pool[random(pool.count)]
        recent.append(choice.id)
        if recent.count > size { recent.removeFirst(recent.count - size) }
        return choice
    }
}
