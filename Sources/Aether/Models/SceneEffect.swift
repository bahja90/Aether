import Foundation

enum SceneEffect: String, Codable, CaseIterable, Identifiable {
    case none = "Still"
    case fog = "Drifting Fog"
    case embers = "Embers"
    var id: Self { self }
    var shaderIndex: Float {
        switch self { case .none: 0; case .fog: 1; case .embers: 2 }
    }
}
