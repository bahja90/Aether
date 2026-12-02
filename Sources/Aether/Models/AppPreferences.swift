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
    @Published private var menuBarVisible: Bool
    /// Removes catalog downloads unused for 30 days at launch (re-downloadable; personal imports never).
    @Published var autoCleanDownloads: Bool { didSet { defaults.set(autoCleanDownloads, forKey: "Aether.AutoCleanDownloads") } }
    var showMenuBar: Bool {
        get { menuBarVisible }
        set {
            guard newValue != menuBarVisible else { return }
            menuBarVisible = newValue
            defaults.set(newValue, forKey: "Aether.ShowMenuBar")
        }
    }
    /// Frame pacing is automatic; users only choose animation speed.
    let sceneFPS = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = AppAppearance(rawValue: defaults.string(forKey: "Aether.Appearance") ?? "") ?? .system
        useWallpaperColors = defaults.object(forKey: "Aether.WallpaperColors") == nil ? true : defaults.bool(forKey: "Aether.WallpaperColors")
        animatePreviews = defaults.object(forKey: "Aether.AnimatePreviews") == nil ? true : defaults.bool(forKey: "Aether.AnimatePreviews")
        restoreOnLaunch = defaults.object(forKey: "Aether.RestoreOnLaunch") == nil ? true : defaults.bool(forKey: "Aether.RestoreOnLaunch")
        menuBarVisible = defaults.object(forKey: "Aether.ShowMenuBar") == nil ? true : defaults.bool(forKey: "Aether.ShowMenuBar")
        autoCleanDownloads = defaults.bool(forKey: "Aether.AutoCleanDownloads")
        defaults.removeObject(forKey: "Aether.SceneFPS")
    }

    /// Zero follows each display, rather than imposing a global refresh ceiling.
    static let frameRateLimits = [0, 15, 24, 30, 48, 50, 60, 75, 90, 100, 120, 144, 165, 180, 200, 240, 360, 480]
    static func validFPS(_ value: Int) -> Int { frameRateLimits.contains(value) ? value : 0 }

    static func sceneFrameRate(limit: Int, displayMaximum: Int) -> Int {
        let maximum = displayMaximum > 0 ? displayMaximum : 60
        let limit = validFPS(limit)
        return limit == 0 ? maximum : min(limit, maximum)
    }

    func resetInterfacePreferences() {
        appearance = .system
        useWallpaperColors = true
        animatePreviews = true
        restoreOnLaunch = true
        showMenuBar = true
    }
}
