import AppKit

@MainActor
final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        CrashRecoveryService.shared.startSession()
    }

    func applicationWillTerminate(_ notification: Notification) {
        CrashRecoveryService.shared.finishSession()
    }
}

@MainActor
final class CrashRecoveryService {
    static let shared = CrashRecoveryService()
    private let markerURL: URL

    init() {
        let support = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("Aether", isDirectory: true)) ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        markerURL = support.appendingPathComponent("ActiveSession")
    }

    func startSession() {
        if FileManager.default.fileExists(atPath: markerURL.path) {
            Task { await DiagnosticsService.shared.record("Previous Aether session ended unexpectedly") }
        }
        try? Data().write(to: markerURL, options: .atomic)
        Task { await DiagnosticsService.shared.record("Aether session started") }
    }

    func finishSession() {
        try? FileManager.default.removeItem(at: markerURL)
        Task { await DiagnosticsService.shared.record("Aether session ended normally") }
    }
}
