import AppKit

@MainActor
final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    private var responsivenessProbe: Timer?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        !MainWindowCoordinator.shared.show()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        CrashRecoveryService.shared.startSession()
        // A click outside a text field being edited ends the editing (and saves it), as in other Mac apps.
        EndEditingOnOutsideClick.install()
        // Bring the wallpapers back even when macOS reopens no window (for example after a restart).
        AppServices.shared.start()
        #if !APPSTORE
        // CI launch smoke test only (SwiftPM build); the App Store build has no test hooks.
        if let path = ProcessInfo.processInfo.environment["AETHER_SMOKE_HEARTBEAT"] {
            let timer = Timer(timeInterval: 0.5, repeats: true) { _ in
                let stamp = String(ProcessInfo.processInfo.systemUptime)
                try? stamp.write(toFile: path, atomically: true, encoding: .utf8)
            }
            RunLoop.main.add(timer, forMode: .common)
            responsivenessProbe = timer
        }
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let support = try? FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: false) {
            ProtectedCatalogCache(root: support.appendingPathComponent("Aether", isDirectory: true)).finishSession()
        }
        AudioReactiveMonitor.shared.stop()
        responsivenessProbe?.invalidate()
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

