import AppKit
import Foundation

/// File → Import Wallpaper Folder: brings the video wallpapers in a folder into Aether. Loose
/// videos in the chosen folder are imported, and so are folders that describe one wallpaper each
/// with a `project.json` (the layout some Windows wallpaper apps use), with their titles. Scene,
/// web and application items are skipped because they contain code (Aether wallpapers never do).
///
/// The app's text names no other product (owner's decision for 0.65, #44, App Review).
enum WallpaperEngineImport {
    struct Item: Equatable {
        let url: URL
        let title: String?
    }

    struct Scan: Equatable {
        var items: [Item] = []
        var skipped = 0
    }

    static let videoExtensions: Set<String> = ["mp4", "m4v", "mov"]

    /// Reads one `project.json`. Returns the media file and title for a video item, nil for
    /// anything else (scene, web, application) or a file that can't be read.
    static func videoItem(projectJSON data: Data, in folder: URL) -> Item? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (object["type"] as? String)?.lowercased() == "video",
              let file = object["file"] as? String, !file.isEmpty,
              !file.contains(".."), !file.hasPrefix("/") else { return nil }
        let url = folder.appendingPathComponent(file)
        guard videoExtensions.contains(url.pathExtension.lowercased()) else { return nil }
        let title = (object["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return Item(url: url, title: title?.isEmpty == false ? String(title!.prefix(80)) : nil)
    }

    /// Looks through the chosen folder and the folders inside it (two levels, which covers both
    /// one item's folder and a folder that holds many of them), plus loose videos in the folder.
    static func scan(folder: URL, fileManager: FileManager = .default) -> Scan {
        var scan = Scan()
        var folders = [folder]
        if let children = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                               options: [.skipsHiddenFiles]) {
            folders += children.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        }
        if let files = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                            options: [.skipsHiddenFiles]) {
            for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
            where videoExtensions.contains(file.pathExtension.lowercased()) && fileManager.isReadableFile(atPath: file.path) {
                scan.items.append(Item(url: file, title: nil))
            }
        }
        for candidate in folders.prefix(2000) {
            let project = candidate.appendingPathComponent("project.json")
            // The size first: the file is only read when it is small enough to be a description.
            guard let size = try? project.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 1_000_000,
                  let data = try? Data(contentsOf: project), data.count < 1_000_000 else { continue }
            if let item = videoItem(projectJSON: data, in: candidate),
               fileManager.isReadableFile(atPath: item.url.path) {
                scan.items.append(item)
            } else {
                scan.skipped += 1
            }
        }
        return scan
    }

    /// Asks for the folder, imports every video item, and reports what happened.
    @MainActor
    static func run(library: WallpaperLibrary) async {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a folder of video wallpapers, or a folder with one subfolder per wallpaper.")
        panel.prompt = String(localized: "Import")
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        let scan = await Task.detached(priority: .userInitiated) { Self.scan(folder: folder) }.value
        var imported = 0
        for item in scan.items {
            guard let wallpaper = await library.importWallpaper(from: item.url) else { continue }
            if let title = item.title, wallpaper.title != title { library.rename(wallpaper, to: title) }
            imported += 1
        }
        if scan.items.isEmpty, scan.skipped == 0 {
            library.notice = String(localized: "No video wallpapers were found in that folder.")
        } else if scan.skipped > 0 {
            library.notice = String(localized: "Imported \(imported) videos. \(scan.skipped) scene, web or app wallpapers were skipped: they contain code, which Aether doesn’t run.")
        } else {
            library.notice = String(localized: "Imported \(imported) videos.")
        }
    }
}
