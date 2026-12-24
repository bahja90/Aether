import XCTest
@testable import Aether

/// 0.66.1 (89): the download count needs consent, the privacy policy is linked in the app, and the
/// catalog inside the app offers only files that still exist (ADR 0018).
@MainActor
final class Release0661Tests: XCTestCase {
    private let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func source(_ path: String) throws -> String {
        try String(contentsOf: repositoryRoot.appendingPathComponent(path), encoding: .utf8)
    }

    func testDownloadCountIsOffUntilThePersonChooses() throws {
        XCTAssertEqual(CommunityStore.countDownloadsKey, "Aether.CountDownloads")
        let store = try source("Sources/Aether/Services/CommunityStore.swift")
        XCTAssertTrue(store.contains("if countsDownloads { _ = try? await Self.session.data(for: Self.downloadCountRequest"),
                      "the count is only sent with consent")
        let saved = UserDefaults.standard.object(forKey: CommunityStore.countDownloadsKey)
        defer { UserDefaults.standard.set(saved, forKey: CommunityStore.countDownloadsKey) }
        UserDefaults.standard.removeObject(forKey: CommunityStore.countDownloadsKey)
        let community = CommunityStore()
        XCTAssertFalse(community.countsDownloads, "no stored choice, nothing is counted")
        community.countsDownloads = true
        XCTAssertTrue(CommunityStore().countsDownloads, "the choice is kept")
        community.countsDownloads = false
        XCTAssertFalse(CommunityStore().countsDownloads, "and can be taken back")
    }

    func testTheWelcomeDoesNotChooseForThePerson() throws {
        XCTAssertTrue(try source("Sources/Aether/Views/OnboardingView.swift").contains("@State private var countsDownloads = false"),
                      "a switch that is already on is not consent")
    }

    func testABackupDoesNotCarryTheChoice() {
        XCTAssertTrue(BackupService.excludedKeys.contains(CommunityStore.countDownloadsKey))
    }

    func testPrivacyPolicyIsLinkedWhereReviewersLook() throws {
        XCTAssertEqual(AetherLinks.privacyPolicy.absoluteString, "https://aetherart.app/privacy.html")
        for file in ["App/AetherApp.swift", "Views/OnboardingView.swift", "Views/SettingsView.swift", "Views/WallpaperActions.swift"] {
            XCTAssertTrue(try source("Sources/Aether/\(file)").contains("AetherLinks.privacyPolicy"), file)
        }
    }

    func testBundledCatalogNamesTheWatermarkedFiles() throws {
        let data = try Data(contentsOf: repositoryRoot.appendingPathComponent("Sources/Aether/Resources/catalog.json"))
        let catalog = try RemoteWallpaperCatalog.decode(data)
        for item in catalog.wallpapers {
            XCTAssertNotNil(item.remoteAsset?.clean, "\(item.title): the public original no longer exists")
        }
    }

    func testNewTextIsTranslated() throws {
        for language in ["de", "ar", "fr", "es", "tr", "ja"] {
            let url = repositoryRoot.appendingPathComponent("Sources/Aether/Resources/\(language).lproj/Localizable.strings")
            let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], language)
            for key in ["Count my downloads for artists", "Privacy Policy"] { XCTAssertNotNil(table[key], "\(language): \(key)") }
            XCTAssertNotNil(table.keys.first { $0.hasPrefix("If “Count my downloads for artists” is on") }, language)
        }
    }
}
