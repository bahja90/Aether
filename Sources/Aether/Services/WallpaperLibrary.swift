import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class WallpaperLibrary: ObservableObject {
    @Published var wallpapers = Wallpaper.samples
    @Published var selection: Wallpaper?
    @Published var presentImporter = false
    @Published var searchText = ""
    @Published var importError: String?

    private let supportedVideoExtensions = ["mp4", "mov", "m4v", "hevc"]
    private let supportedImageExtensions = ["jpg", "jpeg", "png", "heic", "tiff", "webp"]

    init() {
        loadImportedWallpapers()
    }

    var filtered: [Wallpaper] {
        guard !searchText.isEmpty else { return wallpapers }
        return wallpapers.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.collection.localizedCaseInsensitiveContains(searchText)
        }
    }

    func importWallpaper(from url: URL) {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { url.stopAccessingSecurityScopedResource() }
        }

        do {
            let folder = try libraryFolder()
            let ext = url.pathExtension.lowercased()
            guard supportedVideoExtensions.contains(ext) || supportedImageExtensions.contains(ext) else {
                throw ImportFailure.unsupportedFormat
            }

            let safeName = url.deletingPathExtension().lastPathComponent
                .replacingOccurrences(of: "/", with: "-")
            let destination = folder
                .appendingPathComponent("\(safeName)-\(UUID().uuidString.prefix(8))")
                .appendingPathExtension(ext)
            try FileManager.default.copyItem(at: url, to: destination)

            let item = makeWallpaper(for: destination)
            wallpapers.insert(item, at: 0)
            selection = item
        } catch {
            importError = error.localizedDescription
        }
    }

    func toggleFavorite(_ wallpaper: Wallpaper) {
        guard let index = wallpapers.firstIndex(where: { $0.id == wallpaper.id }) else { return }
        wallpapers[index].isFavorite.toggle()
        selection = wallpapers[index]
    }

    private func loadImportedWallpapers() {
        do {
            let folder = try libraryFolder()
            let files = try FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )
            let imported = files
                .filter { url in
                    let ext = url.pathExtension.lowercased()
                    return supportedVideoExtensions.contains(ext) || supportedImageExtensions.contains(ext)
                }
                .sorted { lhs, rhs in
                    let left = try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                    let right = try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                    return (left ?? .distantPast) > (right ?? .distantPast)
                }
                .map(makeWallpaper)
            wallpapers.insert(contentsOf: imported, at: 0)
        } catch {
            importError = error.localizedDescription
        }
    }

    private func libraryFolder() throws -> URL {
        let applicationSupport = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let folder = applicationSupport
            .appendingPathComponent("Aether", isDirectory: true)
            .appendingPathComponent("Wallpapers", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func makeWallpaper(for url: URL) -> Wallpaper {
        let ext = url.pathExtension.lowercased()
        let kind: WallpaperKind = supportedVideoExtensions.contains(ext) ? .animated : .staticImage
        var title = url.deletingPathExtension().lastPathComponent
        if let range = title.range(of: #"-[A-F0-9]{8}$"#, options: .regularExpression) {
            title.removeSubrange(range)
        }
        return Wallpaper(
            title: title,
            collection: "My Wallpapers",
            kind: kind,
            sourceURL: url,
            colors: [.gray, .black],
            resolution: "Local"
        )
    }
}

private enum ImportFailure: LocalizedError {
    case unsupportedFormat

    var errorDescription: String? {
        "Aether cannot import this file format yet."
    }
}
