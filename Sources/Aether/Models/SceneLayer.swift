import Foundation

enum SceneLayerKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case fog = "Fog", embers = "Embers", glow = "Breathing Light"
    case snow = "Snow", rain = "Rain", dust = "Floating Dust", fireflies = "Fireflies", rays = "Light Rays"
    case ripple = "Water Ripple", haze = "Heat Shimmer", sway = "Gentle Sway", lightning = "Lightning"
    case pulse = "Colour Pulse", bloom = "Soft Bloom", vignette = "Vignette"
    // Retain the old raw value for migration, but never offer it in the editor.
    static var allCases: [Self] {
        [.fog, .embers, .snow, .rain, .dust, .fireflies, .rays, .ripple, .haze, .sway, .lightning, .pulse, .bloom, .vignette]
    }
    var id: Self { self }
    var shaderIndex: Float {
        switch self {
        case .fog: 1; case .embers: 2; case .glow: 3; case .snow: 4; case .rain: 5
        case .dust: 6; case .fireflies: 7; case .rays: 8
        case .ripple: 9; case .haze: 10; case .sway: 11; case .lightning: 12
        case .pulse: 13; case .bloom: 14; case .vignette: 15
        }
    }
    /// Effects that move or re-read the picture itself. They need a still image, so they are
    /// skipped when effects are drawn over a video.
    var needsPicture: Bool {
        switch self {
        case .ripple, .haze, .sway, .pulse, .bloom, .vignette: true
        default: false
        }
    }
    /// Shown in the effect picker under the name.
    var summary: String {
        switch self {
        case .fog: String(localized: "Slow mist drifting across the lower half")
        case .embers: String(localized: "Glowing sparks rising")
        case .glow: String(localized: "A slow breathing light")
        case .snow: String(localized: "Three layers of falling snow")
        case .rain: String(localized: "Fine rain streaks")
        case .dust: String(localized: "Tiny lit specks floating in the air")
        case .fireflies: String(localized: "Soft green lights that wander and pulse")
        case .rays: String(localized: "Sunbeams from the top-left corner")
        case .ripple: String(localized: "Water in the lower third ripples gently")
        case .haze: String(localized: "The whole picture shimmers like hot air")
        case .sway: String(localized: "The top of the picture sways as if in wind")
        case .lightning: String(localized: "Occasional distant flashes")
        case .pulse: String(localized: "Brightness and colour breathe slowly")
        case .bloom: String(localized: "Bright areas glow softly")
        case .vignette: String(localized: "Darker edges draw the eye to the centre")
        }
    }
}

struct SceneLayer: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var kind: SceneLayerKind
    var isEnabled = true
    var intensity: Float = 0.6
    var speed: Float = 1
    var reactsToAudio = false
    var safeIntensity: Float { intensity.isFinite ? min(max(intensity, 0), 1) : 0.6 }
    var safeSpeed: Float { speed.isFinite ? min(max(speed, 0.1), 3) : 1 }
    static let limit = 4
    static func normalized(_ layers: [SceneLayer]) -> [SceneLayer] {
        var seen = Set<SceneLayerKind>()
        return Array(layers.filter { $0.kind != .glow && seen.insert($0.kind).inserted }.prefix(limit))
    }
}

