import AppKit
import CryptoKit
import StoreKit
import XCTest
@testable import Aether

/// 0.65.6 (87): the security check. "Support this art" can't be avoided with a copy of a catalog
/// file, a test purchase or an edited library; files from other people are checked before they are
/// opened; backups can't change consent or upgrade state.
final class Release0656Tests: XCTestCase {
    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Release0656-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func picture(_ type: NSBitmapImageRep.FileType = .png, width: Int = 64, height: Int = 32) throws -> Data {
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        return try XCTUnwrap(rep.representation(using: type, properties: [:]))
    }

    private func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    /// The bundled catalog with its first still pointing at `file`'s bytes.
    private func catalog(containing file: Data) throws -> (json: Data, id: UUID) {
        let url = repositoryRoot.appendingPathComponent("Sources/Aether/Resources/catalog.json")
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var items = try XCTUnwrap(root["wallpapers"] as? [[String: Any]])
        let index = try XCTUnwrap(items.firstIndex { $0["kind"] as? String == "Static" })
        var asset = try XCTUnwrap(items[index]["remoteAsset"] as? [String: Any])
        asset["byteCount"] = file.count
        asset["sha256"] = sha256(file)
        items[index]["remoteAsset"] = asset
        items[index]["author"] = "Lina Artist"
        root["wallpapers"] = items
        let id = try XCTUnwrap((items[index]["id"] as? String).flatMap(UUID.init(uuidString:)))
        return (try JSONSerialization.data(withJSONObject: root), id)
    }

    // MARK: Support this art

    func testOnlyARealPurchaseOfThisAppGrantsTheUnlock() {
        func grants(product: String = PurchaseStore.watermarkProductID, nonConsumable: Bool = true, revoked: Bool = false,
                    upgraded: Bool = false, app: String = "com.bahja90.aether",
                    environment: AppStore.Environment = .production) -> Bool {
            PurchaseStore.grantsUnlock(productID: product, isNonConsumable: nonConsumable, isRevoked: revoked,
                                       isUpgraded: upgraded, appBundleID: app, runningBundleID: "com.bahja90.aether",
                                       environment: environment)
        }
        XCTAssertTrue(grants())
        XCTAssertTrue(grants(environment: .sandbox), "App Review and TestFlight buy in the sandbox")
        XCTAssertFalse(grants(environment: .xcode), "a purchase from Xcode's StoreKit test costs nothing")
        XCTAssertFalse(grants(revoked: true), "refunded")
        XCTAssertFalse(grants(upgraded: true))
        XCTAssertFalse(grants(nonConsumable: false))
        XCTAssertFalse(grants(product: "com.example.other"))
        XCTAssertFalse(grants(app: "com.example.other"))
    }

    @MainActor
    func testImportingACopyOfACatalogFileOpensTheCatalogWallpaper() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let art = try picture()
        let catalog = try catalog(containing: art)
        let library = WallpaperLibrary(storageDirectory: folder.appendingPathComponent("Library"))
        try library.acceptCatalog(catalog.json)

        let copy = folder.appendingPathComponent("renamed holiday photo.png")
        try art.write(to: copy)
        let opened = await library.importWallpaper(from: copy)
        XCTAssertEqual(opened?.id, catalog.id)
        XCTAssertEqual(opened?.requiresWatermark, true)
        XCTAssertNotNil(library.notice)
        XCTAssertNil(library.importError)

        // Through a symbolic link, and packed into a Scene with someone else's title.
        let link = folder.appendingPathComponent("link.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: copy)
        let linked = await library.importWallpaper(from: link)
        XCTAssertEqual(linked?.id, catalog.id)
        let scene = folder.appendingPathComponent("mine.aetherscene")
        try SceneArchive.write(manifest: SceneManifest(title: "Mine", author: "Me", authorURL: nil, kind: .staticImage, layers: [],
                                                       clock: nil, depth: false, files: [], createdWith: "test"),
                               media: copy, preview: nil, to: scene)
        let unpacked = await library.importWallpaper(from: scene)
        XCTAssertEqual(unpacked?.id, catalog.id)
        XCTAssertNotEqual(library.wallpaper(id: catalog.id)?.title, "Mine", "publisher details stay")
        XCTAssertFalse(library.wallpapers.contains { $0.remoteAsset == nil })

        // Another picture is still the person's own.
        let own = folder.appendingPathComponent("own.png")
        try picture(width: 40, height: 30).write(to: own)
        let imported = await library.importWallpaper(from: own)
        XCTAssertEqual(imported?.requiresWatermark, false)
    }

    @MainActor
    func testCopiesAlreadyInTheLibraryGetTheirWatermarkAndOwnFilesNever() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let art = try picture()
        let source = folder.appendingPathComponent("a.png")
        let own = folder.appendingPathComponent("b.png")
        try art.write(to: source)
        try picture(width: 40, height: 30).write(to: own)
        let store = folder.appendingPathComponent("Library")
        let library = WallpaperLibrary(storageDirectory: store)
        // Imported before the catalog lists it, like a file put into the folder by hand.
        let first = await library.importWallpaper(from: source)
        let second = await library.importWallpaper(from: own)
        let copyID = try XCTUnwrap(first).id, ownID = try XCTUnwrap(second).id
        XCTAssertEqual(library.wallpaper(id: copyID)?.requiresWatermark, false)

        try library.acceptCatalog(try catalog(containing: art).json)
        let changed = await library.recheckCatalogCopies()
        XCTAssertEqual(changed, [copyID])
        let marked = try XCTUnwrap(library.wallpaper(id: copyID))
        XCTAssertTrue(marked.requiresWatermark)
        XCTAssertFalse(marked.canEditMetadata)
        XCTAssertEqual(marked.displayAuthor, "Lina Artist")
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(marked.sourceURL)), art, "the file is not touched")
        XCTAssertEqual(library.wallpaper(id: ownID)?.requiresWatermark, false)
        let again = await library.recheckCatalogCopies()
        XCTAssertTrue(again.isEmpty)

        // Deleting Library.json doesn't make it a personal import for longer than the next check.
        try FileManager.default.removeItem(at: store.appendingPathComponent("Library.json"))
        let relaunched = WallpaperLibrary(storageDirectory: store)
        let found = await relaunched.recheckCatalogCopies()
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(relaunched.wallpapers.filter { $0.remoteAsset == nil && $0.requiresWatermark }.count, 1)

        // Once the catalog no longer has these bytes, the file counts as the person's own again.
        try relaunched.acceptCatalog(try catalog(containing: Data("other".utf8)).json)
        let released = await relaunched.recheckCatalogCopies()
        XCTAssertEqual(released, found)
        XCTAssertFalse(relaunched.wallpapers.contains { $0.remoteAsset == nil && $0.requiresWatermark })
    }

    func testAFileThatCannotBeReadIsNeitherOwnNorACopy() throws {
        let missing = CatalogArtMatcher.Candidate(id: UUID(), url: URL(fileURLWithPath: "/nonexistent/\(UUID()).png"))
        let result = CatalogArtMatcher.check([missing], among: [.init(id: UUID(), byteCount: 1, sha256: "")])
        XCTAssertEqual(result, CatalogArtMatcher.Result())
    }

    func testRefundsReachTheMacDesktopPictureAndAnUnmarkedCopyIsNeverWritten() throws {
        let services = try String(contentsOf: repositoryRoot.appendingPathComponent("Sources/Aether/App/AppServices.swift"), encoding: .utf8)
        let sink = try XCTUnwrap(services.range(of: "PurchaseStore.shared.$isWatermarkRemoved"))
        XCTAssertFalse(services[sink.lowerBound...].prefix(400).contains(".filter"), "both directions refresh the desktop picture")
        XCTAssertTrue(services.contains("await PurchaseStore.shared.refreshEntitlements()"))
        let standIn = try String(contentsOf: repositoryRoot.appendingPathComponent("Sources/Aether/Services/DesktopStandIn.swift"), encoding: .utf8)
        XCTAssertTrue(standIn.contains("guard let marked = try? WallpaperWatermarkView.posterCopy(of: picture) else {"))
    }

    // MARK: Files from other people

    func testPicturesAreCheckedByContentAndSizeBeforeDecoding() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let good = folder.appendingPathComponent("good.png")
        try picture().write(to: good)
        let size = try XCTUnwrap(UntrustedMedia.checkedImageSize(of: good))
        XCTAssertEqual(size.width, 64)
        XCTAssertEqual(size.height, 32)
        XCTAssertTrue(UntrustedMedia.decodes(good))

        // A PDF named .png is refused by its content (ImageIO opens PDF pages as pictures).
        let pdf = folder.appendingPathComponent("disguised.png")
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 50, height: 50)
        let context = try XCTUnwrap(CGDataConsumer(data: data).flatMap { CGContext(consumer: $0, mediaBox: &box, nil) })
        context.beginPDFPage(nil); context.fill(box); context.endPDFPage(); context.closePDF()
        try (data as Data).write(to: pdf)
        // Refused as unsupported, or not recognised as a picture at all; never accepted.
        XCTAssertNil(try? UntrustedMedia.checkedImageSize(of: pdf))

        XCTAssertNil(try UntrustedMedia.checkedImageSize(of: folder.appendingPathComponent("missing.png")))
        XCTAssertTrue(UntrustedMedia.allowsPixels(width: 16_384, height: 16_384), "the catalog's own limit")
        XCTAssertFalse(UntrustedMedia.allowsPixels(width: 60_000, height: 60_000), "decompression bomb")
        XCTAssertFalse(UntrustedMedia.allowsPixels(width: Int.max, height: 2), "no overflow")
        XCTAssertFalse(UntrustedMedia.allowsPixels(width: 0, height: 10))
    }

    func testFoldersAndSpecialFilesAreNotImported() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertThrowsError(try UntrustedMedia.regularFile(folder))
        let file = folder.appendingPathComponent("a.png"), link = folder.appendingPathComponent("b.png")
        try picture().write(to: file)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        XCTAssertEqual(try UntrustedMedia.regularFile(link).lastPathComponent, "a.png")
    }

    func testScenesWithRepeatedNamesOrHugeSizesAreRefused() {
        let hash = String(repeating: "a", count: 64)
        var manifest = SceneManifest(title: "T", author: "", authorURL: nil, kind: .staticImage, layers: [],
                                     clock: nil, depth: false, files: [], createdWith: "test")
        manifest.files = [.init(role: "media", name: "a.png", byteCount: 10, sha256: hash),
                          .init(role: "preview", name: "A.png", byteCount: 10, sha256: hash)]
        XCTAssertThrowsError(try SceneArchive.validate(manifest), "the second file would replace the checked first one")
        manifest.files = [.init(role: "media", name: "a.png", byteCount: .max, sha256: hash),
                          .init(role: "preview", name: "b.png", byteCount: .max, sha256: hash)]
        XCTAssertThrowsError(try SceneArchive.validate(manifest), "adding the sizes used to crash") { error in
            XCTAssertEqual(error as? SceneArchiveError, .tooLarge)
        }
    }

    func testArtistLinksThatMisleadAreDropped() {
        func link(_ text: String) -> URL? { UntrustedMedia.artistLink(URL(string: text)) }
        XCTAssertNotNil(link("https://lina.example/portfolio"))
        for bad in ["http://lina.example", "https://apple.com@evil.example/", "https://192.168.1.1/admin", "https://localhost/",
                    "https://lina.example:8443/", "javascript:alert(1)", "file:///etc/passwd",
                    "https://lina.example/" + String(repeating: "a", count: 200)] {
            XCTAssertNil(link(bad), bad)
        }
        XCTAssertNil(UntrustedMedia.artistLink(nil))
    }

    // MARK: Backups, playlists and network

    @MainActor
    func testBackupsCannotSwitchOnSharingOrRewindUpgrades() {
        let restored = BackupService.restorable([
            "Aether.Muted": true, "Aether.ShareUsage": true, "Aether.iCloudSync": true, "Aether.LaunchAtLoginWanted": true,
            "Aether.MigrationLevel": 0, "Aether.LastRunVersion": "0.1", "Aether.CommunityID": "x", "NSGlobal": 1
        ])
        XCTAssertEqual(Set(restored.keys), ["Aether.Muted"])
    }

    @MainActor
    func testOversizedBackupsAreNotRead() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("big.aetherbackup")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(BackupService.maximumBytes) + 1) // sparse: takes no space
        try handle.close()
        XCTAssertThrowsError(try BackupService.read(file))
    }

    @MainActor
    func testPlaylistsFromFilesAreBounded() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let automation = AutomationManager(storageDirectory: folder)
        let huge = WallpaperPlaylist(name: String(repeating: "n", count: 5_000),
                                     wallpaperIDs: Array(repeating: UUID(), count: AutomationManager.maximumPlaylistItems + 5))
        let state = AutomationState(playlists: [huge], schedules: [
            WallpaperSchedule(name: "bad", playlistID: huge.id, hour: 99, minute: 0),
            WallpaperSchedule(name: "good", playlistID: huge.id, hour: 8, minute: 30)
        ])
        XCTAssertTrue(automation.restore(from: try JSONEncoder().encode(state), knownDisplayIDs: []))
        XCTAssertEqual(automation.playlists.first?.name.count, 200)
        XCTAssertEqual(automation.playlists.first?.wallpaperIDs.count, AutomationManager.maximumPlaylistItems)
        XCTAssertEqual(automation.schedules.map(\.name), ["good"])
    }

    func testTheInstallationIdentifierNeverFollowsARedirectElsewhere() {
        let from = URL(string: "https://aetherart.app/api/ratings")
        XCTAssertTrue(SameSiteRedirects.allows(URL(string: "https://aetherart.app/api/v2/ratings"), from: from))
        for other in ["https://evil.example/api/ratings", "http://aetherart.app/api/ratings", "https://aetherart.app:444/",
                      "https://user@aetherart.app/", "https://aetherart.app.evil.example/"] {
            XCTAssertFalse(SameSiteRedirects.allows(URL(string: other), from: from), other)
        }
    }

    func testNewStringsAreTranslated() throws {
        let keys = ["“%@” is an Aether wallpaper, so it opens from Aether’s gallery instead of being imported again.",
                    "This picture is too large to open safely. Aether opens pictures up to 300 megapixels."]
        for language in ["de", "ar", "fr", "es", "tr", "ja"] {
            let url = repositoryRoot.appendingPathComponent("Sources/Aether/Resources/\(language).lproj/Localizable.strings")
            let table = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: String])
            for key in keys { XCTAssertNotNil(table[key], "\(language): \(key)") }
        }
    }
}
