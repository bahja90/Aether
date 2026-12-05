import XCTest
@testable import Aether

/// 0.64.10: every finished download is counted for artists with the wallpaper's ID only, and
/// artists reach their page from Help and the Community page.
final class Release06410Tests: XCTestCase {
    func testDownloadCountCarriesOnlyTheWallpaper() throws {
        let id = UUID()
        let request = CommunityStore.downloadCountRequest(wallpaperID: id)
        XCTAssertEqual(request.url?.absoluteString, "https://aetherart.app/api/downloads")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Aether-Client"), "no installation identifier")
        XCTAssertFalse(request.httpShouldHandleCookies)
        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
        XCTAssertEqual(json, ["wallpaperID": id.uuidString.lowercased()])
    }

    func testArtistPageAddress() {
        XCTAssertEqual(AetherLinks.artistPage.absoluteString, "https://aetherart.app/artist.html")
    }
}
