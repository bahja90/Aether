import Foundation

/// Where Aether keeps its files: `~/Library/Application Support/Aether` (inside the sandbox
/// container for the App Store build). Every service asks here instead of building the path itself.
enum AppDataLocation {
    static var supportFolder: URL {
        #if !APPSTORE
        if let isolated = isolatedFolder {
            try? FileManager.default.createDirectory(at: isolated, withIntermediateDirectories: true)
            return isolated
        }
        #endif
        let support = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let folder = support.appendingPathComponent("Aether", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    #if !APPSTORE
    /// SwiftPM builds only (#38): the launch smoke test and the layout capture run against a
    /// temporary folder, so they never read or rewrite the developer's own library. The App Store
    /// build has no such switch.
    static var isolatedFolder: URL? {
        if let path = ProcessInfo.processInfo.environment["AETHER_SMOKE_DATA_DIRECTORY"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return LayoutCaptureRunner.storageDirectory
    }

    /// True for smoke, capture and unit-test runs, which use a key that lives only in memory
    /// instead of the keychain.
    static var isIsolated: Bool {
        isolatedFolder != nil || NSClassFromString("XCTestCase") != nil
    }
    #endif
}
