import Foundation

/// Finds packaged resources without relying on SwiftPM's generated `Bundle.module`.
///
/// `Bundle.module` terminates the process when its bundle is not in one of the
/// build-time locations. Aether is assembled into a macOS app by the release
/// workflow, so resource discovery must also understand a standard `.app`
/// `Contents/Resources` layout.
enum AppResources {
    private static let resourceBundleName = "Aether_Aether.bundle"

    static func url(forResource name: String, withExtension fileExtension: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: fileExtension) {
            return url
        }

        for container in candidateContainers() {
            let bundleURL = container.appendingPathComponent(resourceBundleName, isDirectory: true)
            if let bundle = Bundle(url: bundleURL),
               let url = bundle.url(forResource: name, withExtension: fileExtension) {
                return url
            }
        }

        return nil
    }

    private static func candidateContainers() -> [URL] {
        var candidates = [Bundle.main.resourceURL, Bundle.main.bundleURL]
            .compactMap { $0 }

        if var directory = Bundle.main.executableURL?.deletingLastPathComponent() {
            // Covers SwiftPM command-line and XCTest layouts as well as the app.
            for _ in 0..<5 {
                candidates.append(directory)
                directory.deleteLastPathComponent()
            }
        }

        var seen = Set<String>()
        return candidates.filter { seen.insert($0.standardizedFileURL.path).inserted }
    }
}
