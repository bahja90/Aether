import CoreGraphics
import Foundation

enum SceneLayerKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case fog = "Fog", embers = "Embers", glow = "Breathing Light"
    case snow = "Snow", rain = "Rain", dust = "Floating Dust", fireflies = "Fireflies", rays = "Light Rays"
    case ripple = "Water Ripple", haze = "Heat Shimmer", sway = "Gentle Sway", lightning = "Lightning"
    case pulse = "Colour Pulse", bloom = "Soft Bloom", vignette = "Vignette"
    case visualiser = "Sound Visualiser"
    // Retain the old raw value for migration, but never offer it in the editor.
    static var allCases: [Self] {
        [.fog, .embers, .snow, .rain, .dust, .fireflies, .rays, .ripple, .haze, .sway, .lightning, .pulse, .bloom, .vignette, .visualiser]
    }
    var id: Self { self }
    /// The name shown in the app. The raw value stays as saved in existing settings.
    var title: String {
        switch self {
        case .pulse: "Color Pulse"
        case .visualiser: "Sound Visualizer"
        default: rawValue
        }
    }
    var shaderIndex: Float {
        switch self {
        case .fog: 1; case .embers: 2; case .glow: 3; case .snow: 4; case .rain: 5
        case .dust: 6; case .fireflies: 7; case .rays: 8
        case .ripple: 9; case .haze: 10; case .sway: 11; case .lightning: 12
        case .pulse: 13; case .bloom: 14; case .vignette: 15; case .visualiser: 16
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
        case .pulse: String(localized: "Brightness and color breathe slowly")
        case .bloom: String(localized: "Bright areas glow softly")
        case .vignette: String(localized: "Darker edges draw the eye to the centre")
        case .visualiser: String(localized: "Bars along the bottom that move with music (uses the microphone)")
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
    /// Where on the picture this effect shows (painted in Studio). Nil means everywhere.
    var mask: SceneMask? = nil
    /// The artist offers this setting as a named slider to people who use the Scene.
    var artistControl: SceneArtistControl? = nil
    var safeIntensity: Float { intensity.isFinite ? min(max(intensity, 0), 1) : 0.6 }
    var safeSpeed: Float { speed.isFinite ? min(max(speed, 0.1), 3) : 1 }
    static let limit = 4
    static func normalized(_ layers: [SceneLayer]) -> [SceneLayer] {
        var seen = Set<SceneLayerKind>()
        return Array(layers.filter { $0.kind != .glow && seen.insert($0.kind).inserted }.prefix(limit))
    }
}


/// Where an effect shows, as a small grid over the picture: 255 shows the effect fully, 0 hides it.
/// The renderer smooths between cells, so painted edges look soft.
struct SceneMask: Codable, Hashable, Sendable {
    static let columns = 32
    static let rows = 18
    static let cellCount = columns * rows

    var values: Data

    init(values: Data) { self.values = values }

    static var everywhere: SceneMask { SceneMask(values: Data(repeating: 255, count: cellCount)) }
    static var nowhere: SceneMask { SceneMask(values: Data(repeating: 0, count: cellCount)) }

    /// A mask from a file or catalog with the wrong size is ignored (the effect shows everywhere).
    var isValid: Bool { values.count == Self.cellCount }
    var bytes: [UInt8] { isValid ? [UInt8](values) : [UInt8](repeating: 255, count: Self.cellCount) }
    var coversEverything: Bool { bytes.allSatisfy { $0 == 255 } }

    func value(column: Int, row: Int) -> UInt8 {
        guard (0..<Self.columns).contains(column), (0..<Self.rows).contains(row) else { return 0 }
        return bytes[row * Self.columns + column]
    }

    /// Paints with a soft round brush. `point` is in unit coordinates with the origin at the
    /// top left; `radius` is in cells. `show` paints the effect in, otherwise it is erased.
    mutating func paint(at point: CGPoint, radius: Double, show: Bool) {
        guard point.x.isFinite, point.y.isFinite, radius.isFinite, radius > 0 else { return }
        var cells = bytes
        let target: Double = show ? 255 : 0
        let hard = radius * 0.6
        for row in 0..<Self.rows {
            for column in 0..<Self.columns {
                let dx = (Double(column) + 0.5) - Double(point.x) * Double(Self.columns)
                let dy = (Double(row) + 0.5) - Double(point.y) * Double(Self.rows)
                let distance = (dx * dx + dy * dy).squareRoot()
                guard distance <= radius else { continue }
                let weight = distance <= hard ? 1 : max(0, 1 - (distance - hard) / max(radius - hard, 0.001))
                let index = row * Self.columns + column
                let old = Double(cells[index])
                cells[index] = UInt8(max(0, min(255, (old + (target - old) * weight).rounded())))
            }
        }
        values = Data(cells)
    }
}

/// A slider the artist offers with a Scene: a label they choose and the setting it moves.
struct SceneArtistControl: Codable, Hashable, Sendable {
    enum Setting: String, Codable, CaseIterable, Hashable, Sendable {
        case intensity = "Strength", speed = "Speed"
    }

    static let maximumLabelLength = 32

    var label: String
    var setting: Setting = .intensity

    /// Labels come from other people's files: trimmed, one line, and short.
    var safeLabel: String {
        let oneLine = label.components(separatedBy: .newlines).joined(separator: " ")
        return String(oneLine.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maximumLabelLength))
    }
}
