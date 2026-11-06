import Foundation

enum PlaybackPolicy {
    static func suspensionReason(
        manual: Bool, sleeping: Bool, thermalPressure: Bool,
        lowPower: Bool, battery: Bool, fullScreen: Bool, reduceMotion: Bool = false
    ) -> String? {
        if manual { return "manual pause" }
        if sleeping { return "display sleep" }
        if reduceMotion { return "Reduce Motion" }
        if thermalPressure { return "thermal protection" }
        if lowPower { return "Low Power Mode" }
        if battery { return "battery power" }
        if fullScreen { return "a full-screen application" }
        return nil
    }
}
