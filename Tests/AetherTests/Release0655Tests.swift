import XCTest
@testable import Aether

/// 0.65.5 (86): Discover no longer lists every wallpaper under its rows. All Wallpapers is its own page
/// that adds cards a page at a time as you scroll, with search, sort and filters.
@MainActor
final class Release0655Tests: XCTestCase {
    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: repositoryRoot.appendingPathComponent(path), encoding: .utf8)
    }

    func testAllWallpapersIsAGalleryPageUnderDiscover() {
        XCTAssertEqual(SidebarSection.browse.storageKey.flatMap(SidebarSection.init(storageKey:)), .browse)
        XCTAssertEqual(SidebarSection.browse.navGroup, .discover)
        XCTAssertTrue(SidebarSection.browse.isGallery)
        XCTAssertEqual(SidebarSection.browse.title, "All Wallpapers")
    }

    func testPagingAddsOnePageAndStopsAtTheEnd() {
        let page = GalleryPaging.pageSize
        XCTAssertEqual(GalleryPaging.nextCount(after: page, total: 100_000), 2 * page)
        XCTAssertEqual(GalleryPaging.nextCount(after: page, total: page + 7), page + 7)
        XCTAssertEqual(GalleryPaging.nextCount(after: page, total: 10), 10)
    }

    func testNextPageLoadsTwoRowsBeforeTheEnd() {
        XCTAssertEqual(GalleryPaging.triggerIndex(visible: 60, total: 1000, columns: 5), 50)
        XCTAssertEqual(GalleryPaging.triggerIndex(visible: 4, total: 1000, columns: 5), 0, "a short page still loads more")
        XCTAssertNil(GalleryPaging.triggerIndex(visible: 60, total: 60, columns: 5), "everything is shown")
        XCTAssertNil(GalleryPaging.triggerIndex(visible: 0, total: 0, columns: 5))
    }

    func testDiscoverShowsTheBrowseEntryInsteadOfTheGrid() throws {
        let view = try source("Sources/Aether/Views/DiscoverView.swift")
        XCTAssertTrue(view.contains("} else if section == .discover {\n                    browseAllCard"))
        XCTAssertTrue(view.contains("ForEach(visible)"), "the grid draws only the loaded pages")
        XCTAssertFalse(view.contains("ForEach(wallpapers) { wallpaper in\n                galleryCard"), "no grid of every wallpaper")
        XCTAssertTrue(view.contains("if section == .discover, !text.isEmpty { library.navigationRequest = .browse }"))
    }

    func testNewStringsAreTranslated() throws {
        let keys = ["Browse All Wallpapers", "Search, filter and sort every wallpaper in Aether",
                    "Opens every wallpaper with search and filters",
                    "Every wallpaper in Aether. Search, filter and sort; more appear as you scroll.", "Featured", "All Wallpapers"]
        for language in ["de", "ar", "fr", "es", "tr", "ja"] {
            let url = repositoryRoot.appendingPathComponent("Sources/Aether/Resources/\(language).lproj/Localizable.strings")
            let table = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: String])
            for key in keys { XCTAssertNotNil(table[key], "\(language): \(key)") }
        }
    }
}
