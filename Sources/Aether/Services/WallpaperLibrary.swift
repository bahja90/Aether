import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class WallpaperLibrary: ObservableObject {
    @Published var wallpapers = Wallpaper.samples
    @Published var selection: Wallpaper?
    @Published var presentImporter = false
    @Published var searchText = ""

    var filtered: [Wallpaper] {
        guard !searchText.isEmpty else { return wallpapers }
        return wallpapers.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.collection.localizedCaseInsensitiveContains(searchText)
        }
    }

    func importWallpaper(from url: URL) {
        let videoTypes = ["mp4", "mov", "m4v", "hevc"]
        let kind: WallpaperKind = videoTypes.contains(url.pathExtension.lowercased())
            ? .animated : .staticImage
        let item = Wallpaper(
            title: url.deletingPathExtension().lastPathComponent,
            collection: "My Wallpapers",
            kind: kind,
            sourceURL: url,
            colors: [.gray, .black],
            resolution: "Imported"
        )
        wallpapers.insert(item, at: 0)
        selection = item
    }

    func toggleFavorite(_ wallpaper: Wallpaper) {
        guard let index = wallpapers.firstIndex(where: { $0.id == wallpaper.id }) else { return }
        wallpapers[index].isFavorite.toggle()
        selection = wallpapers[index]
    }
}
