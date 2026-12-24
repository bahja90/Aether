import Foundation

/// Global "Living Scenes" settings: depth tilt for stills, the cursor trail and the desktop clock.
/// Stored as one small JSON value in UserDefaults; unknown or damaged values fall back to defaults.
struct LivingSceneSettings: Codable, Equatable, Sendable {
    var depthEnabled = true
    /// 0...1; mapped to at most a few percent of the screen so text in artwork stays readable.
    var depthStrength: Float = 0.5
    var trailEnabled = true
    var trailStyle: TrailStyle = .aurora
    /// A soft spotlight that follows the pointer over the desktop.
    var pointerLight = false
    /// Water rings spread from a click on the desktop (0.67).
    var clickRipples = true
    var clock = ClockSettings()
    /// Clock position for individual displays (display ID → position); others use `clock.placement`.
    var clockPlacementByDisplay: [String: ClockPlacement] = [:]
    /// The trail, pointer light and clock also appear over video wallpapers.
    var effectsOnVideos = true
    /// Desktop effects draw at no more than 30 frames per second on battery power.
    var lowerFrameRateOnBattery = true

    /// Something on the desktop needs the scene renderer for a still image.
    var needsRenderer: Bool { depthEnabled || trailEnabled || clock.isEnabled || pointerLight || clickRipples }
    /// Something should be drawn over a video wallpaper.
    var needsVideoOverlay: Bool { effectsOnVideos && (trailEnabled || clock.isEnabled || pointerLight || clickRipples) }

    /// The settings one desktop window uses: the wallpaper's own clock (a saved per-wallpaper clock,
    /// else the author's design) and the clock position chosen for that display.
    /// The clock for one display. There is one clock design (0.62); a Scene from an artist shows the
    /// artist's design unless the user chose "Use My Clock" for it. The global switch decides whether
    /// any clock shows, and each display can have its own position.
    func resolved(for wallpaperID: UUID?, displayID: String?, authorClock: ClockSettings? = nil,
                  artistClockOff: Set<UUID> = ArtistClockStore.load()) -> LivingSceneSettings {
        var copy = self
        if let authorClock, !(wallpaperID.map { artistClockOff.contains($0) } ?? false) {
            copy.clock = authorClock
            copy.clock.isEnabled = clock.isEnabled
            copy.clock.showsSeconds = clock.showsSeconds
            copy.clock.greetingName = clock.greetingName
        }
        if let displayID, let placement = clockPlacementByDisplay[displayID] { copy.clock.placement = placement }
        return copy
    }

    /// Depth uses one tuned strength. Stronger settings stretched edges, so the slider was removed
    /// (0.57 testing); `depthStrength` stays in storage only for compatibility.
    static let fixedDepthStrength: Float = 0.15
    var safeDepthStrength: Float { Self.fixedDepthStrength }

    static let storageKey = "Aether.LivingScene.v1"
    static let disabledDepthKey = "Aether.DepthDisabled.v1"

    static func load(from defaults: UserDefaults = .standard) -> LivingSceneSettings {
        guard let data = defaults.data(forKey: storageKey),
              let value = try? JSONDecoder().decode(LivingSceneSettings.self, from: data) else { return LivingSceneSettings() }
        return value
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.storageKey) }
    }

    /// Wallpapers whose owner switched depth off individually.
    static func depthDisabledIDs(in defaults: UserDefaults = .standard) -> Set<UUID> {
        Set((defaults.stringArray(forKey: disabledDepthKey) ?? []).compactMap(UUID.init(uuidString:)))
    }

    static func setDepth(_ enabled: Bool, for id: UUID, in defaults: UserDefaults = .standard) {
        var ids = depthDisabledIDs(in: defaults)
        if enabled { ids.remove(id) } else { ids.insert(id) }
        defaults.set(ids.map(\.uuidString).sorted(), forKey: disabledDepthKey)
    }

    // Decoding tolerates missing keys so later versions can add settings safely.
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = LivingSceneSettings()
        depthEnabled = (try? c.decode(Bool.self, forKey: .depthEnabled)) ?? fallback.depthEnabled
        depthStrength = (try? c.decode(Float.self, forKey: .depthStrength)) ?? fallback.depthStrength
        trailEnabled = (try? c.decode(Bool.self, forKey: .trailEnabled)) ?? fallback.trailEnabled
        trailStyle = (try? c.decode(TrailStyle.self, forKey: .trailStyle)) ?? fallback.trailStyle
        pointerLight = (try? c.decode(Bool.self, forKey: .pointerLight)) ?? fallback.pointerLight
        // Saved before 0.67: someone who switched the trail off gets no rings either.
        clickRipples = (try? c.decode(Bool.self, forKey: .clickRipples)) ?? trailEnabled
        clock = (try? c.decode(ClockSettings.self, forKey: .clock)) ?? fallback.clock
        clockPlacementByDisplay = (try? c.decode([String: ClockPlacement].self, forKey: .clockPlacementByDisplay)) ?? [:]
        effectsOnVideos = (try? c.decode(Bool.self, forKey: .effectsOnVideos)) ?? fallback.effectsOnVideos
        lowerFrameRateOnBattery = (try? c.decode(Bool.self, forKey: .lowerFrameRateOnBattery)) ?? fallback.lowerFrameRateOnBattery
    }
}

enum TrailStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case aurora = "Aurora", ember = "Ember", frost = "Frost", mono = "Moonlight"
    var id: Self { self }
    /// Head-to-tail colours (linear RGB, 0...1).
    var colors: [SIMD3<Float>] {
        switch self {
        case .aurora: [SIMD3(0.49, 0.77, 1.0), SIMD3(0.56, 0.36, 1.0), SIMD3(0.89, 0.42, 1.0), SIMD3(1.0, 0.62, 0.48)]
        case .ember: [SIMD3(1.0, 0.86, 0.55), SIMD3(1.0, 0.52, 0.18), SIMD3(0.92, 0.22, 0.08), SIMD3(0.5, 0.08, 0.04)]
        case .frost: [SIMD3(0.9, 1.0, 1.0), SIMD3(0.48, 0.9, 1.0), SIMD3(0.3, 0.6, 1.0), SIMD3(0.2, 0.3, 0.9)]
        case .mono: [SIMD3(1, 1, 1), SIMD3(0.85, 0.88, 1.0), SIMD3(0.7, 0.74, 0.9), SIMD3(0.5, 0.52, 0.7)]
        }
    }
}

enum ClockStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case thin = "Thin", bold = "Bold Aurora", rounded = "Rounded", serif = "Editorial"
    var id: Self { self }
}

enum ClockPlacement: String, Codable, CaseIterable, Identifiable, Sendable {
    case top = "Top", center = "Center", bottomLeft = "Bottom Left", bottomRight = "Bottom Right", topLeft = "Top Left", topRight = "Top Right"
    var id: Self { self }
    /// Anchor in a unit square, y measured from the top.
    var anchor: SIMD2<Float> {
        switch self {
        case .top: SIMD2(0.5, 0.0)
        case .center: SIMD2(0.5, 0.5)
        case .bottomLeft: SIMD2(0.0, 1.0)
        case .bottomRight: SIMD2(1.0, 1.0)
        case .topLeft: SIMD2(0.0, 0.0)
        case .topRight: SIMD2(1.0, 0.0)
        }
    }
}

/// Clock ink. Gradients colour only the glyphs.
enum ClockColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case white = "White", warm = "Warm White", aurora = "Aurora", sunset = "Sunset", ice = "Ice", gold = "Gold", ink = "Dark Ink"
    var id: Self { self }
    /// One colour for solid inks, several for gradients (linear RGB, 0...1).
    var colors: [SIMD3<Float>] {
        switch self {
        case .white: [SIMD3(1, 1, 1)]
        case .warm: [SIMD3(1.0, 0.94, 0.84)]
        case .aurora: TrailStyle.aurora.colors
        case .sunset: [SIMD3(1.0, 0.78, 0.42), SIMD3(1.0, 0.45, 0.38), SIMD3(0.86, 0.3, 0.62)]
        case .ice: [SIMD3(0.92, 0.99, 1.0), SIMD3(0.55, 0.85, 1.0), SIMD3(0.42, 0.6, 1.0)]
        case .gold: [SIMD3(1.0, 0.93, 0.66), SIMD3(0.93, 0.72, 0.32), SIMD3(0.78, 0.55, 0.2)]
        case .ink: [SIMD3(0.08, 0.09, 0.14)]
        }
    }
    var isGradient: Bool { colors.count > 1 }
    /// Dark ink gets a light halo instead of a shadow.
    var isDark: Bool { self == .ink }
}

struct ClockSettings: Codable, Hashable, Sendable {
    var isEnabled = false
    var style: ClockStyle = .thin
    var placement: ClockPlacement = .top
    /// Relative size, 0.5...2.
    var size: Float = 1
    var showsSeconds = false
    var showsDate = true
    /// When the wallpaper has depth, nearer parts of the picture (such as a character) cover the clock.
    var behindSubject = true
    /// nil follows the style (Bold Aurora is a gradient, the rest white).
    var color: ClockColor? = nil
    /// "Good morning" above the time.
    var showsGreeting = false
    /// Optional name after the greeting ("Good evening, Sam"). Never read from the system.
    var greetingName = ""
    /// The next calendar event under the clock ("14:00 · Team meeting"). Needs calendar access.
    var showsNextEvent = false

    var safeSize: Float { size.isFinite ? min(max(size, 0.5), 2) : 1 }
    var resolvedColor: ClockColor { color ?? (style == .bold ? .aurora : .white) }
    /// The longest greeting name shown on the clock.
    static let greetingNameLimit = 30
    var safeGreetingName: String {
        String(greetingName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.greetingNameLimit))
    }

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let f = ClockSettings()
        isEnabled = (try? c.decode(Bool.self, forKey: .isEnabled)) ?? f.isEnabled
        style = (try? c.decode(ClockStyle.self, forKey: .style)) ?? f.style
        placement = (try? c.decode(ClockPlacement.self, forKey: .placement)) ?? f.placement
        size = (try? c.decode(Float.self, forKey: .size)) ?? f.size
        showsSeconds = (try? c.decode(Bool.self, forKey: .showsSeconds)) ?? f.showsSeconds
        showsDate = (try? c.decode(Bool.self, forKey: .showsDate)) ?? f.showsDate
        behindSubject = (try? c.decode(Bool.self, forKey: .behindSubject)) ?? f.behindSubject
        color = try? c.decode(ClockColor.self, forKey: .color)
        showsGreeting = (try? c.decode(Bool.self, forKey: .showsGreeting)) ?? f.showsGreeting
        greetingName = (try? c.decode(String.self, forKey: .greetingName)) ?? f.greetingName
        showsNextEvent = (try? c.decode(Bool.self, forKey: .showsNextEvent)) ?? f.showsNextEvent
    }
}

/// A saved clock look. Built-in presets plus the user's own.
struct ClockPreset: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var clock: ClockSettings

    static let storageKey = "Aether.ClockPresets.v1"

    static var builtIn: [ClockPreset] {
        func make(_ id: UInt8, _ name: String, _ change: (inout ClockSettings) -> Void) -> ClockPreset {
            var clock = ClockSettings()
            clock.isEnabled = true
            change(&clock)
            return ClockPreset(id: UUID(uuid: (0xC1, 0x0C, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, id)),
                               name: name, clock: clock)
        }
        return [
            make(1, String(localized: "Minimal")) { $0.style = .thin; $0.placement = .top; $0.color = .white },
            make(2, String(localized: "Aurora")) { $0.style = .bold; $0.placement = .center; $0.color = .aurora; $0.size = 1.3 },
            make(3, String(localized: "Editorial")) { $0.style = .serif; $0.placement = .bottomLeft; $0.color = .warm; $0.showsGreeting = true },
            make(4, String(localized: "Sunset")) { $0.style = .rounded; $0.placement = .bottomRight; $0.color = .sunset },
            make(5, String(localized: "Quiet Corner")) { $0.style = .thin; $0.placement = .topRight; $0.size = 0.6; $0.showsDate = false }
        ]
    }

    static func saved(in defaults: UserDefaults = .standard) -> [ClockPreset] {
        guard let data = defaults.data(forKey: storageKey),
              let value = try? JSONDecoder().decode([ClockPreset].self, from: data) else { return [] }
        return Array(value.prefix(30))
    }

    static func save(_ presets: [ClockPreset], to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(Array(presets.prefix(30))) { defaults.set(data, forKey: storageKey) }
    }
}

/// Clocks the user saved for individual wallpapers (wallpaper ID → clock).
/// Scenes whose artist's clock the user replaced with their own (0.62). Per-wallpaper clock designs
/// from 0.61 (`Aether.WallpaperClocks.v1`) are no longer read: there is one clock design.
enum ArtistClockStore {
    static let storageKey = "Aether.ArtistClockOff.v1"

    static func load(from defaults: UserDefaults = .standard) -> Set<UUID> {
        Set((defaults.stringArray(forKey: storageKey) ?? []).compactMap(UUID.init(uuidString:)))
    }

    static func setUsesArtistClock(_ uses: Bool, for id: UUID, in defaults: UserDefaults = .standard) {
        var off = load(from: defaults)
        if uses { off.remove(id) } else { off.insert(id) }
        defaults.set(off.map(\.uuidString).sorted(), forKey: storageKey)
    }
}

/// How one wallpaper replaces another on a display.
enum WallpaperTransition: String, Codable, CaseIterable, Identifiable, Sendable {
    case fade = "Fade", dissolve = "Slow Dissolve", slide = "Slide"
    var id: Self { self }
    var duration: TimeInterval {
        switch self { case .fade: 0.35; case .dissolve: 1.4; case .slide: 0.7 }
    }
}

/// "Screen saver mode": after the Mac has been idle for a while, the desktop wallpapers are lifted
/// above all windows until the pointer moves or a key is pressed. App Store apps cannot install a
/// real screen saver, so this lives inside Aether.
struct IdleScreenSettings: Codable, Equatable, Sendable {
    var isEnabled = false
    var minutes = 5
    /// A screen saver of its own per display (display ID → wallpaper ID), separate from the
    /// desktop. Displays without one show their desktop wallpaper, as before 0.64. Optional, so
    /// settings saved by earlier versions still load, and earlier versions ignore it.
    var screenSavers: [String: UUID]?
    static let choices = [1, 2, 5, 10, 15, 30]

    func screenSaver(for displayID: String) -> UUID? { screenSavers?[displayID] }

    mutating func setScreenSaver(_ wallpaperID: UUID?, for displayID: String) {
        var map = screenSavers ?? [:]
        map[displayID] = wallpaperID
        screenSavers = map.isEmpty ? nil : map
    }
    static let storageKey = "Aether.IdleScreen.v1"
    var safeMinutes: Int { Self.choices.contains(minutes) ? minutes : 5 }

    static func load(from defaults: UserDefaults = .standard) -> IdleScreenSettings {
        guard let data = defaults.data(forKey: storageKey),
              let value = try? JSONDecoder().decode(IdleScreenSettings.self, from: data) else { return IdleScreenSettings() }
        return value
    }
    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.storageKey) }
    }
}

extension Notification.Name {
    static let livingSceneSettingsChanged = Notification.Name("Aether.LivingSceneSettingsChanged")
}
