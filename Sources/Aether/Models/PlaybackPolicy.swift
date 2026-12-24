import Foundation

/// The reason is shown after "Paused for", so it is translated (0.65 QA: Arabic showed "battery power").
enum PlaybackPolicy {
    static func suspensionReason(
        manual: Bool, sleeping: Bool, thermalPressure: Bool,
        lowPower: Bool, battery: Bool, fullScreen: Bool, reduceMotion: Bool = false,
        appRule: Bool = false
    ) -> String? {
        if manual { return String(localized: "manual pause") }
        if sleeping { return String(localized: "display sleep") }
        if reduceMotion { return String(localized: "Reduce Motion") }
        if thermalPressure { return String(localized: "thermal protection") }
        if lowPower { return String(localized: "Low Power Mode") }
        if battery { return String(localized: "battery power") }
        if appRule { return String(localized: "an app you chose") }
        if fullScreen { return String(localized: "a full-screen application") }
        return nil
    }
}
