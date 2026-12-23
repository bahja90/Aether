import CryptoKit
import Foundation

/// The `.aetherscene` package: one picture or video plus settings (effects, clock design, credit).
/// It never contains code. Layout:
///
///     "AETHERSCENE1"            12 bytes
///     manifest length           4 bytes, big-endian
///     manifest                  UTF-8 JSON (`SceneManifest`)
///     files                     concatenated in manifest order
///
/// Readers check every length, name, type and SHA-256 before using a file.
struct SceneManifest: Codable, Equatable {
    struct File: Codable, Equatable {
        /// "media" (exactly one), "preview" (optional JPEG/PNG still) or "clip" (optional
        /// MP4/MOV preview clip of a few seconds, added in 0.63.3).
        var role: String
        var name: String
        var byteCount: Int64
        var sha256: String
    }

    var format = 1
    var title: String
    var author: String
    var authorURL: String?
    var kind: WallpaperKind
    var layers: [SceneLayer]
    var clock: ClockSettings?
    /// The author suggests 3D depth for this still.
    var depth: Bool
    var files: [File]
    var createdWith: String
}

enum SceneArchiveError: LocalizedError, Equatable {
    case notAScene, unsupportedVersion, damaged(String), tooLarge, unsupportedFile(String)

    var errorDescription: String? {
        switch self {
        case .notAScene: String(localized: "This file is not an Aether scene.")
        case .unsupportedVersion: String(localized: "This scene was made with a newer version of Aether. Update Aether to open it.")
        case .damaged(let detail): String(localized: "This scene file is damaged (\(detail)).")
        case .tooLarge: String(localized: "This scene is larger than Aether accepts (2 GB).")
        case .unsupportedFile(let name): String(localized: "This scene contains a file Aether does not accept: \(name).")
        }
    }
}

enum SceneArchive {
    static let fileExtension = "aetherscene"
    static let magic = Data("AETHERSCENE1".utf8)
    static let maximumManifestBytes = 256 * 1024
    static let maximumTotalBytes: Int64 = 2 * 1024 * 1024 * 1024
    static let previewExtensions: Set<String> = ["jpg", "jpeg", "png"]
    static let clipExtensions: Set<String> = ["mp4", "mov", "m4v"]

    static func mediaExtensions() -> Set<String> {
        ImportFileType.imageExtensions.union(ImportFileType.videoExtensions)
    }

    /// Only letters, digits, dot, dash and underscore; no folders.
    static func safeName(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        let cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        let trimmed = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: ".-"))
        return String((trimmed.isEmpty ? "scene" : trimmed).prefix(80))
    }

    /// Checks the manifest on its own (also used by tests and the importer).
    static func validate(_ manifest: SceneManifest) throws {
        guard manifest.format == 1 else { throw SceneArchiveError.unsupportedVersion }
        guard manifest.files.count <= 3 else { throw SceneArchiveError.damaged("too many files") }
        let media = manifest.files.filter { $0.role == "media" }
        guard media.count == 1 else { throw SceneArchiveError.damaged("no picture or video") }
        guard manifest.files.filter({ $0.role == "preview" }).count <= 1,
              manifest.files.filter({ $0.role == "clip" }).count <= 1 else { throw SceneArchiveError.damaged("repeated files") }
        // Two files with one name would let the second replace the first after its checksum passed.
        guard Set(manifest.files.map { $0.name.lowercased() }).count == manifest.files.count else {
            throw SceneArchiveError.damaged("repeated files")
        }
        var total: Int64 = 0
        for file in manifest.files {
            // Each size on its own first, so adding them up can't overflow.
            guard file.byteCount <= maximumTotalBytes else { throw SceneArchiveError.tooLarge }
            guard file.byteCount > 0, file.sha256.count == 64,
                  file.sha256.allSatisfy({ $0.isHexDigit }), file.name == safeName(file.name) else {
                throw SceneArchiveError.damaged(file.name)
            }
            let ext = (file.name as NSString).pathExtension.lowercased()
            switch file.role {
            case "media": guard mediaExtensions().contains(ext) else { throw SceneArchiveError.unsupportedFile(file.name) }
            case "preview": guard previewExtensions.contains(ext) else { throw SceneArchiveError.unsupportedFile(file.name) }
            case "clip":
                guard clipExtensions.contains(ext) else { throw SceneArchiveError.unsupportedFile(file.name) }
                guard file.byteCount <= ScenePreviewClip.maximumBytes else { throw SceneArchiveError.damaged("preview clip too large") }
            default: throw SceneArchiveError.unsupportedFile(file.name)
            }
            total += file.byteCount
        }
        guard total <= maximumTotalBytes else { throw SceneArchiveError.tooLarge }
        guard manifest.layers.count <= SceneLayer.limit else { throw SceneArchiveError.damaged("too many effects") }
        if manifest.kind == .animated, manifest.depth { throw SceneArchiveError.damaged("depth on a video") }
    }

    // MARK: Writing

    /// Writes a scene from a library wallpaper's file and settings.
    static func write(manifest base: SceneManifest, media: URL, preview: Data?, clip: URL? = nil, to destination: URL) throws {
        var manifest = base
        // Scenes are shared and submitted: nothing personal leaves the Mac (0.64.16). The clock
        // greeting name is the person's own, and the original file name can be too.
        manifest.clock?.greetingName = ""
        let mediaExtension = media.pathExtension.lowercased()
        let mediaName = safeName("media." + (mediaExtension.isEmpty ? "dat" : mediaExtension))
        var files = [SceneManifest.File(role: "media", name: mediaName, byteCount: try size(of: media), sha256: try sha256(of: media))]
        if let preview {
            files.append(.init(role: "preview", name: "preview.jpg", byteCount: Int64(preview.count),
                               sha256: SHA256.hash(data: preview).map { String(format: "%02x", $0) }.joined()))
        }
        if let clip {
            let ext = clip.pathExtension.lowercased()
            files.append(.init(role: "clip", name: "clip." + (clipExtensions.contains(ext) ? ext : "mp4"),
                               byteCount: try size(of: clip), sha256: try sha256(of: clip)))
        }
        manifest.files = files
        try validate(manifest)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = try encoder.encode(manifest)
        guard json.count <= maximumManifestBytes else { throw SceneArchiveError.damaged("settings too large") }

        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let out = try FileHandle(forWritingTo: destination)
        defer { try? out.close() }
        var length = UInt32(json.count).bigEndian
        try out.write(contentsOf: magic)
        try out.write(contentsOf: Data(bytes: &length, count: 4))
        try out.write(contentsOf: json)
        let input = try FileHandle(forReadingFrom: media)
        defer { try? input.close() }
        while let chunk = try input.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
            try out.write(contentsOf: chunk)
        }
        if let preview { try out.write(contentsOf: preview) }
        if let clip {
            let clipInput = try FileHandle(forReadingFrom: clip)
            defer { try? clipInput.close() }
            while let chunk = try clipInput.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
                try out.write(contentsOf: chunk)
            }
        }
    }

    // MARK: Reading

    struct Extracted {
        let manifest: SceneManifest
        let media: URL
        let preview: URL?
        var clip: URL? = nil
    }

    /// Reads just the manifest (for showing what a scene contains).
    static func readManifest(from url: URL) throws -> SceneManifest {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        return try readHeader(input, fileSize: try size(of: url)).manifest
    }

    /// Checks the whole package and copies its files into `folder`.
    static func extract(_ url: URL, to folder: URL) throws -> Extracted {
        let total = try size(of: url)
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        let (manifest, dataStart) = try readHeader(input, fileSize: total)
        let expected = manifest.files.reduce(Int64(0)) { $0 + $1.byteCount }
        guard total - dataStart == expected else { throw SceneArchiveError.damaged("unexpected length") }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var media: URL?
        var preview: URL?
        var clip: URL?
        for file in manifest.files {
            let destination = folder.appendingPathComponent(file.name)
            FileManager.default.createFile(atPath: destination.path, contents: nil)
            let out = try FileHandle(forWritingTo: destination)
            var hasher = SHA256()
            var remaining = file.byteCount
            while remaining > 0 {
                let count = Int(min(remaining, 4 * 1024 * 1024))
                guard let chunk = try input.read(upToCount: count), chunk.count == count else {
                    try? out.close()
                    throw SceneArchiveError.damaged("file ends early")
                }
                hasher.update(data: chunk)
                try out.write(contentsOf: chunk)
                remaining -= Int64(count)
            }
            try out.close()
            let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            guard digest == file.sha256.lowercased() else { throw SceneArchiveError.damaged("checksum") }
            switch file.role {
            case "media": media = destination
            case "clip": clip = destination
            default: preview = destination
            }
        }
        guard let media else { throw SceneArchiveError.damaged("no picture or video") }
        return Extracted(manifest: manifest, media: media, preview: preview, clip: clip)
    }

    private static func readHeader(_ input: FileHandle, fileSize: Int64) throws -> (manifest: SceneManifest, dataStart: Int64) {
        guard fileSize > Int64(magic.count + 4), let head = try input.read(upToCount: magic.count), head == magic else {
            throw SceneArchiveError.notAScene
        }
        guard let lengthBytes = try input.read(upToCount: 4), lengthBytes.count == 4 else { throw SceneArchiveError.notAScene }
        let length = lengthBytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard length > 0, Int(length) <= maximumManifestBytes,
              Int64(length) + Int64(magic.count + 4) <= fileSize,
              let json = try input.read(upToCount: Int(length)), json.count == Int(length) else {
            throw SceneArchiveError.damaged("settings")
        }
        let manifest: SceneManifest
        do { manifest = try JSONDecoder().decode(SceneManifest.self, from: json) }
        catch { throw SceneArchiveError.damaged("settings") }
        try validate(manifest)
        return (manifest, Int64(magic.count + 4) + Int64(length))
    }

    static func size(of url: URL) throws -> Int64 {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values.fileSize ?? 0)
    }

    static func sha256(of url: URL) throws -> String {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hasher = SHA256()
        while let chunk = try input.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
