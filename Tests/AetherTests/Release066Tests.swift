import AppKit
import CryptoKit
import XCTest
@testable import Aether

/// 0.66 (88): the public copies of Aether wallpapers have the watermark inside the picture, and the
/// originals come from Aether's server for a purchase it checked (ADR 0017).
@MainActor
final class Release066Tests: XCTestCase {
    private let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("Release066-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    private func picture(width: Int, height: Int = 32) throws -> Data {
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        return try XCTUnwrap(rep.representation(using: .png, properties: [:]))
    }

    /// The bundled catalog, its first still published as `published`, with `clean` as the original
    /// (nil: a catalog from before the change).
    private func catalog(published: Data, clean: Data?, change: ((inout [String: Any]) -> Void)? = nil) throws -> (json: Data, id: UUID) {
        let url = repositoryRoot.appendingPathComponent("Sources/Aether/Resources/catalog.json")
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var items = try XCTUnwrap(root["wallpapers"] as? [[String: Any]])
        let index = try XCTUnwrap(items.firstIndex { $0["kind"] as? String == "Static" })
        var asset = try XCTUnwrap(items[index]["remoteAsset"] as? [String: Any])
        asset["byteCount"] = published.count
        asset["sha256"] = sha256(published)
        asset["clean"] = clean.map { ["sha256": sha256($0), "byteCount": $0.count, "extension": "png"] as [String: Any] }
        change?(&asset)
        items[index]["remoteAsset"] = asset
        root["wallpapers"] = items
        let id = try XCTUnwrap((items[index]["id"] as? String).flatMap(UUID.init(uuidString:)))
        return (try JSONSerialization.data(withJSONObject: root), id)
    }

    /// Puts a file into the protected cache, so a test never needs the network.
    private func cache(_ data: Data, as asset: RemoteWallpaperAsset, in store: URL, keys: any CatalogKeyStore) throws {
        let file = folder.appendingPathComponent(UUID().uuidString)
        try data.write(to: file)
        let url = try ProtectedCatalogCache(root: store, keys: keys).store(file, asset: asset)
        try FileManager.default.removeItem(at: url)
    }

    private func isCached(_ asset: RemoteWallpaperAsset, in store: URL, keys: any CatalogKeyStore) -> Bool {
        ProtectedCatalogCache(root: store, keys: keys).contains(asset)
    }

    // MARK: Catalog

    func testCatalogWithOriginalsIsReadAndBadOnesAreRefused() throws {
        let marked = try picture(width: 64), clean = try picture(width: 65)
        let good = try RemoteWallpaperCatalog.decode(catalog(published: marked, clean: clean).json)
        let asset = try XCTUnwrap(good.wallpapers.first { $0.remoteAsset?.clean != nil }?.remoteAsset)
        XCTAssertEqual(asset.cleanVersion?.sha256, sha256(clean))
        XCTAssertEqual(asset.cleanVersion?.byteCount, Int64(clean.count))
        XCTAssertEqual(asset.cleanVersion?.url.pathExtension, "png")
        XCTAssertEqual(asset.hasBurnedInMark(inFileWithHash: sha256(marked).uppercased()), true)
        XCTAssertEqual(asset.hasBurnedInMark(inFileWithHash: sha256(clean)), false)
        XCTAssertNil(asset.hasBurnedInMark(inFileWithHash: sha256(Data("other".utf8))))

        func refused(_ key: String, _ value: Any) {
            XCTAssertThrowsError(try RemoteWallpaperCatalog.decode(catalog(published: marked, clean: clean) {
                var entry = $0["clean"] as? [String: Any] ?? [:]
                entry[key] = value
                $0["clean"] = entry
            }.json), "\(key) = \(value)")
        }
        refused("sha256", sha256(marked)) // the public file would be the original
        refused("sha256", "../../../etc/passwd")
        refused("byteCount", 0)
        refused("byteCount", RemoteWallpaperCatalog.maximumAssetBytes + 1)
        refused("extension", "mp4")
        refused("extension", "png/../x")
    }

    func testAFileCanNeverClaimToHaveTheMark() throws {
        var item = Wallpaper.samples[0]
        item.hasBurnedInMark = true
        let data = try JSONEncoder().encode(item)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("hasBurnedInMark"))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["hasBurnedInMark"] = true
        let decoded = try JSONDecoder().decode(Wallpaper.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertFalse(decoded.hasBurnedInMark)
        // Everything else is saved: a new property that is missing from CodingKeys would be lost.
        let stored = Set(Mirror(reflecting: item).children.compactMap(\.label)).subtracting(["hasBurnedInMark"])
        XCTAssertEqual(stored, Set(Wallpaper.CodingKeys.allCases.map(\.rawValue)))
    }

    // MARK: Which file is on the Mac

    func testDownloadsMadeBeforeTheChangeStayUsableAndCountAsOriginals() async throws {
        let original = try picture(width: 65), marked = try picture(width: 64)
        let store = folder.appendingPathComponent("Library"), keys = InMemoryCatalogKeyStore()
        let before = WallpaperLibrary(storageDirectory: store, catalogKeys: keys)
        let old = try catalog(published: original, clean: nil)
        try before.acceptCatalog(old.json)
        let item = try XCTUnwrap(before.wallpaper(id: old.id))
        try cache(original, as: XCTUnwrap(item.remoteAsset), in: store, keys: keys)
        before.signedPurchase = { nil }
        before.countDownload = { _ in }
        let downloaded = await before.downloadWallpaper(item)
        XCTAssertEqual(downloaded?.hasBurnedInMark, false)

        // The catalog moves to watermarked copies while Aether runs…
        try before.acceptCatalog(catalog(published: marked, clean: original).json)
        let kept = try XCTUnwrap(before.wallpaper(id: old.id))
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(kept.sourceURL)), original)
        XCTAssertFalse(kept.hasBurnedInMark, "the watermark is drawn over it")
        XCTAssertTrue(kept.requiresWatermark)

        // … and is still found after a relaunch.
        let after = WallpaperLibrary(storageDirectory: store, catalogKeys: keys)
        await after.openDownloadedWallpapers()
        let reopened = try XCTUnwrap(after.wallpaper(id: old.id))
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(reopened.sourceURL)), original)
        XCTAssertFalse(reopened.hasBurnedInMark)
        XCTAssertFalse(after.needsCopyMatch(isSupporter: true))
        XCTAssertTrue(after.needsCopyMatch(isSupporter: false))
    }

    func testPurchaseAndRefundSwapTheFile() async throws {
        let clean = try picture(width: 65), marked = try picture(width: 64)
        let store = folder.appendingPathComponent("Library"), keys = InMemoryCatalogKeyStore()
        let library = WallpaperLibrary(storageDirectory: store, catalogKeys: keys)
        let entry = try catalog(published: marked, clean: clean)
        try library.acceptCatalog(entry.json)
        let item = try XCTUnwrap(library.wallpaper(id: entry.id))
        let asset = try XCTUnwrap(item.remoteAsset), cleanAsset = try XCTUnwrap(asset.cleanVersion)
        try cache(marked, as: asset, in: store, keys: keys)

        // Without the purchase: the marked copy, and nobody asks the server.
        library.signedPurchase = { nil }
        library.countDownload = { _ in }
        library.downloadClean = { _, _, _, _, _ in XCTFail("no purchase, no request"); throw CleanFileService.Failure.refused }
        let free = await library.downloadWallpaper(item)
        XCTAssertEqual(free?.hasBurnedInMark, true)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(free?.sourceURL)), marked)

        // Bought, but the server can't be reached: the marked copy stays.
        library.signedPurchase = { "signed-by-apple" }
        library.downloadClean = { _, _, _, _, _ in throw CleanFileService.Failure.unavailable }
        var changed: [UUID] = []
        var outcome = await library.matchCopies(isSupporter: true) { changed.append($0) }
        XCTAssertEqual(outcome, .tryAgainSoon)
        library.downloadClean = { _, _, _, _, _ in throw CleanFileService.Failure.refused }
        outcome = await library.matchCopies(isSupporter: true) { changed.append($0) }
        XCTAssertEqual(outcome, .tryAgainLater)
        XCTAssertTrue(changed.isEmpty)
        XCTAssertEqual(library.wallpaper(id: entry.id)?.sourceURL, free?.sourceURL)

        // A wrong file from the server is never shown.
        library.downloadClean = { _, _, _, folder, _ in
            let file = folder.appendingPathComponent(UUID().uuidString)
            try Data("not the wallpaper".utf8).write(to: file)
            return file
        }
        outcome = await library.matchCopies(isSupporter: true) { changed.append($0) }
        XCTAssertEqual(outcome, .tryAgainSoon)
        XCTAssertTrue(changed.isEmpty)
        XCTAssertFalse(isCached(cleanAsset, in: store, keys: keys))

        // The original arrives: it replaces the marked copy, also in the protected cache.
        let id = entry.id
        library.downloadClean = { wanted, wallpaper, purchase, folder, _ in
            XCTAssertEqual(wanted.sha256, cleanAsset.sha256)
            XCTAssertEqual(wallpaper, id)
            XCTAssertEqual(purchase, "signed-by-apple")
            let file = folder.appendingPathComponent(UUID().uuidString)
            try clean.write(to: file)
            return file
        }
        outcome = await library.matchCopies(isSupporter: true) { changed.append($0) }
        XCTAssertEqual(outcome, .done)
        XCTAssertEqual(changed, [entry.id])
        let bought = try XCTUnwrap(library.wallpaper(id: entry.id))
        XCTAssertFalse(bought.hasBurnedInMark)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(bought.sourceURL)), clean)
        XCTAssertTrue(isCached(cleanAsset, in: store, keys: keys))
        XCTAssertFalse(isCached(asset, in: store, keys: keys))

        // Refunded: the marked copy comes back and the original leaves the Mac.
        library.signedPurchase = { nil }
        try cache(marked, as: asset, in: store, keys: keys)
        outcome = await library.matchCopies(isSupporter: false) { changed.append($0) }
        XCTAssertEqual(outcome, .done)
        XCTAssertEqual(changed, [entry.id, entry.id])
        XCTAssertEqual(library.wallpaper(id: entry.id)?.hasBurnedInMark, true)
        XCTAssertFalse(isCached(cleanAsset, in: store, keys: keys))

        // Removing the download removes both versions.
        try cache(clean, as: cleanAsset, in: store, keys: keys)
        try library.delete(XCTUnwrap(library.wallpaper(id: entry.id)))
        XCTAssertFalse(isCached(asset, in: store, keys: keys))
        XCTAssertFalse(isCached(cleanAsset, in: store, keys: keys))
        XCTAssertEqual(library.wallpaper(id: entry.id)?.hasBurnedInMark, false)
    }

    func testSupportersDownloadFallsBackToTheMarkedCopyWhenTheServerIsAway() async throws {
        let clean = try picture(width: 65), marked = try picture(width: 64)
        let store = folder.appendingPathComponent("Library"), keys = InMemoryCatalogKeyStore()
        let library = WallpaperLibrary(storageDirectory: store, catalogKeys: keys)
        let entry = try catalog(published: marked, clean: clean)
        try library.acceptCatalog(entry.json)
        let item = try XCTUnwrap(library.wallpaper(id: entry.id))
        try cache(marked, as: XCTUnwrap(item.remoteAsset), in: store, keys: keys)
        library.signedPurchase = { "signed-by-apple" }
        library.downloadClean = { _, _, _, _, _ in throw URLError(.notConnectedToInternet) }
        let counted = expectation(description: "one download is counted, and not on the live website")
        library.countDownload = { id in
            XCTAssertEqual(id, entry.id)
            counted.fulfill()
        }
        var needsRetry = false
        library.cleanCopyMissing = { [weak library] in needsRetry = library?.needsCopyMatch(isSupporter: true) == true }
        let result = await library.downloadWallpaper(item)
        XCTAssertEqual(result?.hasBurnedInMark, true)
        XCTAssertTrue(needsRetry, "the swap is tried again later")
        XCTAssertNil(library.operationError)
        await fulfillment(of: [counted], timeout: 5)
    }

    func testCopiesOfBothVersionsAreRecognised() throws {
        let clean = try picture(width: 65), marked = try picture(width: 64)
        let entry = try catalog(published: marked, clean: clean)
        let wallpapers = try RemoteWallpaperCatalog.decode(entry.json).wallpapers
        let assets = CatalogArtMatcher.assets(in: wallpapers)
        XCTAssertEqual(assets.count, wallpapers.count * 2, "every wallpaper has two versions")
        let first = folder.appendingPathComponent("a.png"), second = folder.appendingPathComponent("b.png")
        try clean.write(to: first)
        try marked.write(to: second)
        let original = try CatalogArtMatcher.match(first, among: assets), published = try CatalogArtMatcher.match(second, among: assets)
        XCTAssertEqual(original?.id, entry.id)
        XCTAssertEqual(original?.hasBurnedInMark, false)
        XCTAssertEqual(published?.id, entry.id)
        XCTAssertEqual(published?.hasBurnedInMark, true)
    }

    // MARK: Where the mark is

    /// The same numbers are checked by the website's tests for `mark.js`.
    func testTheMarkIsWhereThePublishedCopiesHaveIt() throws {
        let still = BurnedInMark.frame(in: CGSize(width: 5504, height: 3072))
        XCTAssertEqual(still.minX, 440.32, accuracy: 0.01)
        XCTAssertEqual(still.minY, 2503.36, accuracy: 0.01)
        XCTAssertEqual(still.width, 1238.4, accuracy: 0.01)
        XCTAssertEqual(still.height, 261.44, accuracy: 0.01)
        XCTAssertTrue(CGRect(x: 0, y: 0, width: 200, height: 60).contains(BurnedInMark.frame(in: CGSize(width: 200, height: 60))))
        let script = try String(contentsOf: repositoryRoot.appendingPathComponent("Packaging/mark-wallpaper.swift"), encoding: .utf8)
        for number in ["picture.width / 1600", "360 * scale", "76 * scale", "picture.width * 0.08", "picture.height * 0.9 - height"] {
            XCTAssertTrue(script.contains(number), "mark-wallpaper.swift: \(number)")
        }
    }

    func testTheDrawnMarkCoversTheOneInThePictureOnlyWhereItIsVisible() {
        let still = CGSize(width: 5504, height: 3072), air = CGSize(width: 1470, height: 956)
        func frame(_ display: CGSize, _ mode: WallpaperScalingMode = .fill, _ crop: CropPosition = .center, visible: CGRect? = nil) -> CGRect? {
            BurnedInMark.frame(picture: still, on: display, mode: mode, crop: crop, visible: visible)
        }
        XCTAssertNotNil(frame(CGSize(width: 2560, height: 1440)))
        XCTAssertNotNil(frame(air), "a MacBook's screen cuts the sides off, but not the mark")
        XCTAssertNotNil(frame(CGSize(width: 1512, height: 982)))
        XCTAssertNotNil(frame(CGSize(width: 1080, height: 1920), .fit))
        XCTAssertNil(frame(CGSize(width: 1080, height: 1920)), "a portrait display")
        XCTAssertNil(frame(CGSize(width: 3440, height: 1440), .fill, CropPosition(x: 0.5, y: 0)), "an ultrawide display showing the top")
        XCTAssertNil(frame(air, .fill, CropPosition(x: 1, y: 0.5)), "cropped to the right side")
        XCTAssertNotNil(frame(air, visible: CGRect(x: 0, y: 33, width: 1470, height: 956 - 33 - 80)), "above the Dock")
        XCTAssertNil(frame(air, visible: CGRect(x: 0, y: 33, width: 1470, height: 956 - 33 - 160)), "behind a large Dock")
        XCTAssertNil(BurnedInMark.frame(picture: .zero, on: air, mode: .fill, crop: .center))
    }

    func testFreeWallpapersAlwaysGetADrawnMark() throws {
        let file = folder.appendingPathComponent("a.png")
        try picture(width: 640, height: 360).write(to: file)
        var item = Wallpaper(title: "T", collection: "C", category: .nature, kind: .staticImage, sourceURL: file,
                             palette: WallpaperLibrary.placeholderPalette, variants: [], contentOrigin: .catalog)
        let content = NSView(frame: CGRect(x: 0, y: 0, width: 1280, height: 720))
        func added() -> CGRect {
            let view = WallpaperWatermarkView.add(to: content, for: item, picture: WallpaperEngine.mediaSize(of: item),
                                                  mode: .fill, crop: .center, corner: CGPoint(x: 16, y: 16))
            content.layoutSubtreeIfNeeded()
            defer { view.removeFromSuperview() }
            return view.frame
        }
        XCTAssertEqual(added(), CGRect(x: 16, y: 16, width: 360, height: 76), "an original: in the corner")
        item.hasBurnedInMark = true
        let over = added(), mark = BurnedInMark.frame(in: CGSize(width: 640, height: 360))
        XCTAssertEqual(over.minX, mark.minX * 2, accuracy: 1)
        XCTAssertEqual(over.maxY, 720 - mark.minY * 2, accuracy: 1)
        XCTAssertEqual(over.width, mark.width * 2, accuracy: 1)
    }

    func testTheDesktopPictureOfACleanFileIsNeverReusedForAMarkedOne() {
        let id = UUID()
        let names = [(false, false), (false, true), (true, false), (true, true)].map {
            DesktopStandIn.fileName(displayID: "1", wallpaperID: id, watermarked: $0.0, burnedIn: $0.1)
        }
        XCTAssertEqual(Set(names).count, 4)
    }

    // MARK: What is sent

    func testOnlyTheSignedPurchaseIsSentAndOnlyToAether() throws {
        let request = try CleanFileService.passRequest("a.b.c")
        XCTAssertEqual(request.url?.absoluteString, "https://aetherart.app/api/clean/pass")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.httpBody, Data(#"{"transaction":"a.b.c"}"#.utf8))
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Aether-Client"))
        XCTAssertFalse(request.httpShouldHandleCookies)

        let id = UUID(), pass = String(repeating: "a", count: 64)
        let file = CleanFileService.fileRequest(id, pass: pass)
        XCTAssertEqual(file.url?.absoluteString, "https://aetherart.app/api/clean/\(id.uuidString.lowercased())")
        XCTAssertEqual(file.value(forHTTPHeaderField: "Authorization"), "Bearer \(pass)")
        XCTAssertTrue(CleanFileService.isPass(pass))
        XCTAssertFalse(CleanFileService.isPass(pass + "\r\nX: y"))
        for bad in ["http://aetherart.app/api/clean/a", "https://aetherart.app.example.com/", "https://aetherart.app:8443/",
                    "https://aetherart.app@example.com/", "https://cdn.aetherart.app/a.png"] {
            XCTAssertFalse(CleanFileService.isTrusted(URL(string: bad)!), bad)
        }
        XCTAssertFalse(RemoteWallpaperCatalog.isAllowed(try XCTUnwrap(file.url)), "originals never come from public storage")
    }

    func testServerAnswersDecideWhetherToAskAgain() {
        XCTAssertEqual(CleanFileService.Failure(status: 401), .passExpired)
        for status in [400, 403, 404, 429] { XCTAssertEqual(CleanFileService.Failure(status: status), .refused) }
        for status in [500, 502, 503, 302, 206] { XCTAssertEqual(CleanFileService.Failure(status: status), .unavailable) }
    }

    func testNothingIsSwappedBeforeApplesRecordsWereRead() throws {
        XCTAssertFalse(PurchaseStore().hasReadEntitlements)
        XCTAssertNil(PurchaseStore().signedPurchase)
        let services = try String(contentsOf: repositoryRoot.appendingPathComponent("Sources/Aether/App/AppServices.swift"), encoding: .utf8)
        XCTAssertTrue(services.contains("guard store.hasReadEntitlements else { return }"))
    }

    func testNewStringsAreTranslated() throws {
        let sources = try ["Views/PurchaseControls.swift", "Views/WhatsNewView.swift"].map {
            try String(contentsOf: repositoryRoot.appendingPathComponent("Sources/Aether/\($0)"), encoding: .utf8)
        }.joined()
        let keys = ["Downloading your wallpapers again without the watermark…",
                    "Aether can’t reach its server. Your wallpapers keep the watermark until it can, and Aether tries again by itself.",
                    "Aether’s server didn’t send the wallpapers without the watermark. Aether tries again in a few hours. If this stays, write to contact@aetherart.app.",
                    "When you’ve bought Support This Art, Aether sends the purchase record signed by Apple to aetherart.app, which checks it before it sends a wallpaper without the watermark. It contains no name, email address or payment details.",
                    "Support This Art goes further",
                    "Aether wallpapers now have the watermark inside the picture. When you’ve bought Support This Art, Aether gets each wallpaper without it from its own server, so artists’ originals are no longer public."]
        for key in keys { XCTAssertTrue(sources.contains(key), key) }
        for language in ["de", "ar", "fr", "es", "tr", "ja"] {
            let url = repositoryRoot.appendingPathComponent("Sources/Aether/Resources/\(language).lproj/Localizable.strings")
            let table = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: String])
            for key in keys { XCTAssertNotNil(table[key], "\(language): \(key)") }
        }
    }
}
