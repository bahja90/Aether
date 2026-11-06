import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: Self { self }
    var colorScheme: ColorScheme? {
        switch self { case .system: nil; case .light: .light; case .dark: .dark }
    }
}

@MainActor
final class AppPreferences: ObservableObject {
    private let defaults: UserDefaults
    @Published var appearance: AppAppearance { didSet { defaults.set(appearance.rawValue, forKey: "Aether.Appearance") } }
    @Published var useWallpaperColors: Bool { didSet { defaults.set(useWallpaperColors, forKey: "Aether.WallpaperColors") } }
    @Published var animatePreviews: Bool { didSet { defaults.set(animatePreviews, forKey: "Aether.AnimatePreviews") } }
    @Published var restoreOnLaunch: Bool { didSet { defaults.set(restoreOnLaunch, forKey: "Aether.RestoreOnLaunch") } }
    @Published var showMenuBar: Bool { didSet { defaults.set(showMenuBar, forKey: "Aether.ShowMenuBar") } }
    @Published var sceneFPS: Int { didSet {
        let valid = Self.validFPS(sceneFPS)
        if valid != sceneFPS { sceneFPS = valid }
        defaults.set(valid, forKey: "Aether.SceneFPS")
    } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = AppAppearance(rawValue: defaults.string(forKey: "Aether.Appearance") ?? "") ?? .system
        useWallpaperColors = defaults.object(forKey: "Aether.WallpaperColors") as? Bool ?? true
        animatePreviews = defaults.object(forKey: "Aether.AnimatePreviews") as? Bool ?? true
        restoreOnLaunch = defaults.object(forKey: "Aether.RestoreOnLaunch") as? Bool ?? true
        showMenuBar = defaults.object(forKey: "Aether.ShowMenuBar") as? Bool ?? true
        sceneFPS = Self.validFPS(defaults.object(forKey: "Aether.SceneFPS") as? Int ?? 30)
    }

    static func validFPS(_ value: Int) -> Int { [15, 30, 60].contains(value) ? value : 30 }

    func resetInterfacePreferences() {
        appearance = .system
        useWallpaperColors = true
        animatePreviews = true
        restoreOnLaunch = true
        showMenuBar = true
        sceneFPS = 30
    }
}
