import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers
import XCTest
@testable import Aether

final class Release056Tests: XCTestCase {
    // MARK: Import file types
    func testTextAndOtherNonMediaFilesAreRefusedWithAClearMessage() {
        let text = URL(fileURLWithPath: "/tmp/notes.txt")
        XCTAssertThrowsError(try ImportFileType.classify(text, contentType: .plainText)) { error in
            XCTAssertEqual(error as? ImportFileType.Failure, .unsupported("notes.txt"))
            let message = error.localizedDescription
            XCTAssertTrue(message.contains("isn’t a supported wallpaper file"), message)
            XCTAssertFalse(message.localizedCaseInsensitiveContains("decoder"), "never the codec message")
        }
        XCTAssertThrowsError(try ImportFileType.classify(URL(fileURLWithPath: "/tmp/a.pdf"), contentType: .pdf))
        XCTAssertThrowsError(try ImportFileType.classify(URL(fileURLWithPath: "/tmp/a.zip"), contentType: .zip))
        XCTAssertThrowsError(try ImportFileType.classify(URL(fileURLWithPath: "/tmp/noextension"), contentType: nil))
    }

    func testImagesAndVideosAreClassifiedByTypeOrExtension() throws {
        XCTAssertEqual(try ImportFileType.classify(URL(fileURLWithPath: "/tmp/a.png"), contentType: .png), .staticImage)
        XCTAssertEqual(try ImportFileType.classify(URL(fileURLWithPath: "/tmp/a.heic"), contentType: .heic), .staticImage)
        XCTAssertEqual(try ImportFileType.classify(URL(fileURLWithPath: "/tmp/a.mov"), contentType: .quickTimeMovie), .animated)
        XCTAssertEqual(try ImportFileType.classify(URL(fileURLWithPath: "/tmp/a.mp4"), contentType: .mpeg4Movie), .animated)
        // Unknown type but a known extension (e.g. a file without metadata) still imports.
        XCTAssertEqual(try ImportFileType.classify(URL(fileURLWithPath: "/tmp/a.webm"), contentType: nil), .animated)
        XCTAssertEqual(try ImportFileType.classify(URL(fileURLWithPath: "/tmp/a.JPG"), contentType: .data), .staticImage)
    }

    // MARK: Pause for a while
    func testPauseDurations() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 22, minute: 15)))
        XCTAssertEqual(PauseDuration.oneHour.end(from: now, calendar: calendar), now.addingTimeInterval(3600))
        let tomorrow = try XCTUnwrap(PauseDuration.untilTomorrow.end(from: now, calendar: calendar))
        let parts = calendar.dateComponents([.day, .hour, .minute], from: tomorrow)
        XCTAssertEqual(parts.day, 3); XCTAssertEqual(parts.hour, 7); XCTAssertEqual(parts.minute, 0)
        XCTAssertNil(PauseDuration.untilNextLogin.end(from: now, calendar: calendar))
        // Just after midnight "until tomorrow" still means the next morning, not 7 hours later today.
        let early = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 0, minute: 30)))
        XCTAssertEqual(calendar.component(.day, from: try XCTUnwrap(PauseDuration.untilTomorrow.end(from: early, calendar: calendar))), 4)
    }

    // MARK: Storage cleanup
    func testCleanupNeverTouchesImportsFavouritesOrWallpapersInUse() {
        let palette = WallpaperPalette(primary: "000000", secondary: "111111", accent: "FFFFFF")
        let asset = RemoteWallpaperAsset(url: URL(string: "https://cdn.aetherart.app/a.png")!,
                                         thumbnailURL: URL(string: "https://cdn.aetherart.app/a.jpg")!,
                                         sha256: String(repeating: "a", count: 64), byteCount: 1)
        func catalog(_ title: String, favourite: Bool = false) -> Wallpaper {
            var w = Wallpaper(title: title, collection: "C", category: .abstract, kind: .staticImage,
                              sourceURL: URL(fileURLWithPath: "/tmp/\(title).png"), palette: palette, variants: [], remoteAsset: asset)
            w.isFavorite = favourite
            return w
        }
        let old = catalog("old"), applied = catalog("applied"), favourite = catalog("fav", favourite: true)
        let recent = catalog("recent"), fresh = catalog("fresh")
        let personal = Wallpaper(title: "mine", collection: "My Wallpapers", category: .unspecified, kind: .staticImage,
                                 sourceURL: URL(fileURLWithPath: "/tmp/mine.png"), palette: palette, variants: [])
        let now = Date(), longAgo = now.addingTimeInterval(-60 * 86_400)
        var dates = [old, applied, favourite, recent].reduce(into: [String: Date]()) { $0[$1.id.uuidString] = longAgo }
        dates[fresh.id.uuidString] = now.addingTimeInterval(-2 * 86_400)
        let result = StorageCleanup.candidates([old, applied, favourite, recent, fresh, personal], applied: [applied.id],
                                               lastUsed: [recent.id: now.addingTimeInterval(-86_400)],
                                               downloadedAt: dates, olderThanDays: 30, now: now)
        XCTAssertEqual(result.map(\.title), ["old"])
    }

    // MARK: Global shortcuts
    func testShortcutModifiersAndLabels() {
        let modifiers = HotKeyManager.carbonModifiers(from: [.command, .option, .control])
        XCTAssertEqual(modifiers, UInt32(cmdKey | optionKey | controlKey))
        XCTAssertEqual(HotKeyManager.symbols(modifiers), "⌃⌥⌘")
        XCTAssertTrue(HotKeyManager.isAcceptable(modifiers))
        XCTAssertFalse(HotKeyManager.isAcceptable(HotKeyManager.carbonModifiers(from: [.shift])), "plain typing is never captured")
        XCTAssertFalse(HotKeyManager.isAcceptable(0))
        XCTAssertEqual(HotKeyManager.keyLabel(keyCode: UInt16(kVK_RightArrow), characters: nil), "→")
        XCTAssertEqual(HotKeyManager.keyLabel(keyCode: UInt16(kVK_ANSI_N), characters: "n"), "N")
        let defaults = HotKeyManager.Shortcut.defaults
        XCTAssertEqual(Set(defaults.keys), Set(HotKeyManager.Action.allCases))
        XCTAssertEqual(Set(defaults.values.map { "\($0.keyCode)-\($0.carbonModifiers)" }).count, 3, "defaults never collide")
        XCTAssertEqual(defaults[.next]?.display, "⌃⌥⌘→")
    }

    func testTrialDefaultsToFifteenSeconds() {
        XCTAssertEqual(WallpaperTrial.defaultDuration, 15)
    }

    // MARK: Batch 2: resumable downloads, community, what's new, notifications
    func testResumePlanContinuesOnlyFromMatchingRanges() {
        XCTAssertEqual(ResumePlan.startOffset(requested: 0, status: 200, contentRange: nil, total: 100), 0)
        XCTAssertEqual(ResumePlan.startOffset(requested: 40, status: 200, contentRange: nil, total: 100), 0, "range ignored: restart")
        XCTAssertEqual(ResumePlan.startOffset(requested: 40, status: 206, contentRange: "bytes 40-99/100", total: 100), 40)
        XCTAssertNil(ResumePlan.startOffset(requested: 40, status: 206, contentRange: "bytes 0-99/100", total: 100), "wrong start")
        XCTAssertNil(ResumePlan.startOffset(requested: 40, status: 206, contentRange: "bytes 40-99/120", total: 100), "file changed")
        XCTAssertNil(ResumePlan.startOffset(requested: 40, status: 416, contentRange: nil, total: 100))
        XCTAssertEqual(RemoteWallpaperCatalog.maximumAssetBytes, 2 * 1024 * 1024 * 1024)
    }

    private func bundledCatalogJSON() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Aether/Resources/catalog.json")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    func testCommunityEntriesCarryAnHTTPSArtistWebsite() throws {
        var json = try bundledCatalogJSON()
        var items = try XCTUnwrap(json["wallpapers"] as? [[String: Any]])
        items[0]["collection"] = "Community"
        items[0]["author"] = "Lina Artist"
        items[0]["authorURL"] = "https://lina.example/portfolio"
        json["wallpapers"] = items
        let manifest = try RemoteWallpaperCatalog.decode(JSONSerialization.data(withJSONObject: json))
        let first = try XCTUnwrap(manifest.wallpapers.first)
        XCTAssertEqual(first.authorURL?.host, "lina.example")
        XCTAssertTrue(first.isCommunity)
        XCTAssertFalse(manifest.wallpapers.dropFirst().contains(where: \.isCommunity))
        items[0]["authorURL"] = "http://lina.example"
        json["wallpapers"] = items
        XCTAssertThrowsError(try RemoteWallpaperCatalog.decode(JSONSerialization.data(withJSONObject: json)), "only https links")
    }

    func testWhatsNewShowsOnceForUpdatersButNotNewInstalls() {
        XCTAssertTrue(WhatsNew.shouldShow(lastSeen: "", current: "0.56", completedOnboarding: true), "updating from 0.55")
        XCTAssertTrue(WhatsNew.shouldShow(lastSeen: "0.55", current: "0.56", completedOnboarding: true))
        XCTAssertFalse(WhatsNew.shouldShow(lastSeen: "0.56", current: "0.56", completedOnboarding: true))
        XCTAssertFalse(WhatsNew.shouldShow(lastSeen: "", current: "0.56", completedOnboarding: false), "new install sees onboarding")
        XCTAssertFalse(WhatsNew.highlights.isEmpty)
    }

    func testArrivalNotificationText() {
        XCTAssertEqual(NotificationText.arrivals(["Aurora"], community: 0), "“Aurora”")
        let text = NotificationText.arrivals(["A", "B", "C", "D"], community: 2)
        XCTAssertTrue(text.hasPrefix("“A”, “B”"), text)
        XCTAssertTrue(text.contains("2 more"), text)
        XCTAssertTrue(text.contains("community"), text)
    }
}
