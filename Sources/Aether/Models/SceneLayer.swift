import Foundation

enum SceneLayerKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case fog = "Fog", embers = "Embers", glow = "Breathing Light"
    // Retain the old raw value for migration, but never offer it in the editor.
    static var allCases: [Self] { [.fog, .embers] }
    var id: Self { self }
    var shaderIndex: Float { switch self { case .fog: 1; case .embers: 2; case .glow: 3 } }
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

