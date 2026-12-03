import Foundation

/// Finds packaged resources without relying on SwiftPM's generated `Bundle.module`.
///
/// `Bundle.module` terminates the process when its bundle is not in one of the
/// build-time locations. Aether is assembled into a macOS app by the release
/// workflow, so resource discovery must also understand a standard `.app`
/// `Contents/Resources` layout.
enum AppResources {
    private static let resourceBundleName = "Aether_Aether.bundle"

    static func url(
        forResource name: String,
        withExtension fileExtension: String,
        subdirectory: String? = nil
    ) -> URL? {
        if let url = Bundle.main.url(
            forResource: name,
            withExtension: fileExtension,
            subdirectory: subdirectory
        ) {
            return url
        }

        for container in candidateContainers() {
            var directURL = container
            if let subdirectory { directURL.appendPathComponent(subdirectory, isDirectory: true) }
            directURL = directURL
                .appendingPathComponent(name)
                .appendingPathExtension(fileExtension)
            if FileManager.default.fileExists(atPath: directURL.path) {
                return directURL
            }

            let bundleURL = container.appendingPathComponent(resourceBundleName, isDirectory: true)
            if let bundle = Bundle(url: bundleURL),
               let url = bundle.url(
                   forResource: name,
                   withExtension: fileExtension,
                   subdirectory: subdirectory
               ) {
                return url
            }
        }

        if subdirectory != nil {
            return url(forResource: name, withExtension: fileExtension, subdirectory: nil)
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

#if DEBUG
        // SwiftPM tests execute from an XCTest bundle rather than the app
        // executable. Keep source resources discoverable for debug/test runs;
        // this path is excluded from release builds.
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        candidates.append(
            packageRoot.appendingPathComponent("Sources/Aether/Resources", isDirectory: true)
        )
        candidates.append(
            packageRoot.appendingPathComponent("Sources/Aether/DepthModel", isDirectory: true)
        )
#endif

        var seen = Set<String>()
        return candidates.filter { seen.insert($0.standardizedFileURL.path).inserted }
    }
}
