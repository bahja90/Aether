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
    var clock = ClockSettings()

    /// Something on the desktop needs the scene renderer for a still image.
    var needsRenderer: Bool { depthEnabled || trailEnabled || clock.isEnabled || pointerLight }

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
        clock = (try? c.decode(ClockSettings.self, forKey: .clock)) ?? fallback.clock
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

struct ClockSettings: Codable, Equatable, Sendable {
    var isEnabled = false
    var style: ClockStyle = .thin
    var placement: ClockPlacement = .top
    /// Relative size, 0.5...2.
    var size: Float = 1
    var showsSeconds = false
    var showsDate = true
    /// When the wallpaper has depth, nearer parts of the picture (such as a character) cover the clock.
    var behindSubject = true

    var safeSize: Float { size.isFinite ? min(max(size, 0.5), 2) : 1 }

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
    }
}

extension Notification.Name {
    static let livingSceneSettingsChanged = Notification.Name("Aether.LivingSceneSettingsChanged")
}
