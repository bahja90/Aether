import AppKit
import CryptoKit
import XCTest
@testable import Aether

final class Release055Tests: XCTestCase {
    // MARK: Next / previous
    func testCycleWrapsAndStartsAtFirst() {
        let ids = [UUID(), UUID(), UUID()]
        XCTAssertEqual(WallpaperCycle.next(after: nil, in: ids), ids[0])
        XCTAssertEqual(WallpaperCycle.next(after: ids[0], in: ids), ids[1])
        XCTAssertEqual(WallpaperCycle.next(after: ids[2], in: ids), ids[0])
        XCTAssertEqual(WallpaperCycle.next(after: UUID(), in: ids), ids[0])
        XCTAssertNil(WallpaperCycle.next(after: nil, in: []))
    }

    // MARK: New displays
    func testOnlyNeverSeenUnassignedDisplaysAreMirrored() {
        let targets = NewDisplayPolicy.mirrorTargets(connected: ["main", "old", "new"], known: ["main", "old"],
                                                     assigned: ["main"], mainID: "main", enabled: true)
        XCTAssertEqual(targets, ["new"], "a known display the user cleared is never refilled")
        XCTAssertTrue(NewDisplayPolicy.mirrorTargets(connected: ["main", "new"], known: ["main"], assigned: ["main"],
                                                     mainID: "main", enabled: false).isEmpty)
        XCTAssertTrue(NewDisplayPolicy.mirrorTargets(connected: ["main", "new"], known: ["main"], assigned: [],
                                                     mainID: "main", enabled: true).isEmpty)
        XCTAssertTrue(NewDisplayPolicy.mirrorTargets(connected: ["a", "b"], known: [], assigned: ["a"],
                                                     mainID: "a", enabled: true).isEmpty, "first launch only records")
    }

    // MARK: Span
    func testSpanSlicesFollowArrangementAndStayInsideImage() throws {
        // Two 2560×1440 displays side by side, a 5120×1440 panorama.
        let image = CGSize(width: 5120, height: 1440)
        let regions = SpanLayout.regions(imageSize: image, screens: [
            (id: "left", frame: CGRect(x: 0, y: 0, width: 2560, height: 1440)),
            (id: "right", frame: CGRect(x: 2560, y: 0, width: 2560, height: 1440))
        ])
        XCTAssertEqual(regions["left"], CGRect(x: 0, y: 0, width: 2560, height: 1440))
        XCTAssertEqual(regions["right"], CGRect(x: 2560, y: 0, width: 2560, height: 1440))

        // Raised external display: its slice must come from higher in the image (smaller y).
        let mixed = SpanLayout.regions(imageSize: CGSize(width: 5504, height: 3072), screens: [
            (id: "main", frame: CGRect(x: 0, y: 0, width: 1512, height: 982)),
            (id: "ext", frame: CGRect(x: 1512, y: 300, width: 2560, height: 1440))
        ])
        let main = try XCTUnwrap(mixed["main"]), ext = try XCTUnwrap(mixed["ext"])
        XCTAssertLessThan(ext.minY, main.minY)
        XCTAssertLessThanOrEqual(main.maxX, ext.minX + 1)
        for rect in [main, ext] {
            XCTAssertTrue(CGRect(x: 0, y: 0, width: 5504, height: 3072).contains(rect))
            XCTAssertGreaterThan(rect.width, 0)
        }
        XCTAssertTrue(SpanLayout.regions(imageSize: .zero, screens: [(id: "a", frame: .zero)]).isEmpty)
    }

    // MARK: macOS desktop sync
    func testOnlyPersonalStillImagesSyncToTheMacOSDesktop() {
        let palette = WallpaperPalette(primary: "000000", secondary: "111111", accent: "FFFFFF")
        let personal = Wallpaper(title: "Mine", collection: "My Wallpapers", category: .unspecified, kind: .staticImage,
                                 sourceURL: URL(fileURLWithPath: "/tmp/mine.jpg"), palette: palette, variants: [],
                                 contentOrigin: .personal)
        let video = Wallpaper(title: "Clip", collection: "My Wallpapers", category: .unspecified, kind: .animated,
                              sourceURL: URL(fileURLWithPath: "/tmp/clip.mov"), palette: palette, variants: [],
                              contentOrigin: .personal)
        let pack = Wallpaper(title: "Pack", collection: "Pack", category: .unspecified, kind: .staticImage,
                             sourceURL: URL(fileURLWithPath: "/tmp/pack.jpg"), palette: palette, variants: [],
                             contentOrigin: .downloadedPack)
        let asset = RemoteWallpaperAsset(url: URL(string: "https://cdn.aetherart.app/a.png")!,
                                         thumbnailURL: URL(string: "https://cdn.aetherart.app/a.jpg")!,
                                         sha256: String(repeating: "a", count: 64), byteCount: 1)
        let catalog = Wallpaper(title: "Catalog", collection: "C", category: .abstract, kind: .staticImage,
                                palette: palette, variants: [], remoteAsset: asset)
        XCTAssertTrue(SystemDesktopSync.isEligible(personal))
        XCTAssertFalse(SystemDesktopSync.isEligible(video))
        XCTAssertFalse(SystemDesktopSync.isEligible(pack), "pack art carries the watermark")
        XCTAssertFalse(SystemDesktopSync.isEligible(catalog), "catalog art never leaves protected storage")
        XCTAssertEqual(SystemDesktopSync.options(for: .fit)[.allowClipping] as? Bool, false)
        XCTAssertEqual(SystemDesktopSync.options(for: .fill)[.allowClipping] as? Bool, true)
    }

    // MARK: Security
    func testPackHostsMustBePublic() {
        for host in ["localhost", "router.local", "nas.lan", "printer", "127.0.0.1", "10.0.0.5", "172.20.1.1",
                     "192.168.1.10", "169.254.3.3", "100.64.0.1", "0.0.0.0", "224.0.0.1", "::1", "[::1]",
                     "fd12:3456::1", "fe80::1", "::ffff:192.168.0.1", "intranet.corp"] {
            XCTAssertTrue(NetworkAddressPolicy.isLocalOrPrivate(host: host), host)
        }
        for host in ["cdn.aetherart.app", "example.com", "8.8.8.8", "172.32.0.1", "2606:4700::1111"] {
            XCTAssertFalse(NetworkAddressPolicy.isLocalOrPrivate(host: host), host)
        }
        XCTAssertFalse(WallpaperPack.isRemoteHTTPS(URL(string: "https://192.168.1.2/pack.json")!))
        XCTAssertTrue(WallpaperPack.isRemoteHTTPS(URL(string: "https://example.com/pack.json")!))
    }

    func testUpdateManifestRequiresAValidSignatureFromTheEmbeddedKey() throws {
        let key = Curve25519.Signing.PrivateKey()
        let publicKey = key.publicKey.rawRepresentation.base64EncodedString()
        var manifest = UpdateManifest(version: "0.56", build: 48, minimumSystemVersion: "14.0",
                                      downloadURL: URL(string: "https://aetherart.app/Aether-0.56.zip")!,
                                      releaseNotesURL: nil, sha256: String(repeating: "ab", count: 32), signature: nil)
        XCTAssertFalse(manifest.isTrusted(publicKeyBase64: publicKey), "unsigned")
        manifest.signature = try key.signature(for: manifest.signedPayload).base64EncodedString()
        XCTAssertTrue(manifest.isTrusted(publicKeyBase64: publicKey))
        XCTAssertFalse(manifest.isTrusted(publicKeyBase64: nil), "no embedded key means no updates")
        XCTAssertFalse(manifest.isTrusted(publicKeyBase64: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()))
        var tampered = manifest; tampered.downloadURL = URL(string: "https://evil.example/Aether.zip")!
        XCTAssertFalse(tampered.isTrusted(publicKeyBase64: publicKey))
        var insecure = manifest; insecure.downloadURL = URL(string: "http://aetherart.app/Aether.zip")!
        XCTAssertFalse(insecure.isTrusted(publicKeyBase64: publicKey))
    }

    func testDiagnosticsUseAnonymousTokensAndHideTheHomeFolder() {
        let a = DiagnosticsService.token("MAG321UP OLED", kind: "display")
        XCTAssertEqual(a, DiagnosticsService.token("MAG321UP OLED", kind: "display"), "stable for correlation")
        XCTAssertFalse(a.contains("MAG321UP"))
        XCTAssertTrue(a.hasPrefix("display#"))
        XCTAssertNotEqual(a, DiagnosticsService.token("AORUS FI32U", kind: "display"))
        XCTAssertEqual(DiagnosticsService.redactPaths("Failed at /Users/bahja/Pictures/x.jpg"), "Failed at ~/Pictures/x.jpg")
    }

    // MARK: Detail preview
    func testPreviewHeightGrowsWithPanelButStaysBounded() {
        XCTAssertEqual(WallpaperDetailLayout.previewMaxHeight(panelHeight: 100), 110)
        XCTAssertEqual(WallpaperDetailLayout.previewMaxHeight(panelHeight: 600), 228, accuracy: 0.5)
        XCTAssertEqual(WallpaperDetailLayout.previewMaxHeight(panelHeight: 2000), 340)
    }
}
