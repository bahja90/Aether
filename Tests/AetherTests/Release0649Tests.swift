import XCTest
import CoreGraphics
@testable import Aether

/// 0.64.9: always open on Discover, Free Up Space shows what it did, small copies of the
/// user's pictures on disk, and gallery cards that redraw only when they change.
@MainActor
final class Release0649Tests: XCTestCase {
    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("aether-0649-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    private func picture(width: Int, height: Int, alpha: Bool) throws -> CGImage {
        let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info))
        context.setFillColor(CGColor(red: 0.5, green: 0.2, blue: 0.9, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    func testEveryLaunchStartsOnDiscover() {
        XCTAssertEqual(SidebarSection.launchSection, .discover)
    }

    func testFreeUpSpaceReportsWhatItFreedAndKeepsTheFolders() throws {
        let one = try temporaryFolder(), two = try temporaryFolder()
        try Data(repeating: 1, count: 200_000).write(to: one.appendingPathComponent("a.png"))
        let nested = two.appendingPathComponent("inner", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(repeating: 2, count: 100_000).write(to: nested.appendingPathComponent("b.thumb"))
        let before = TemporaryFiles.size(of: [one, two])
        XCTAssertGreaterThanOrEqual(before, 300_000)
        let freed = TemporaryFiles.empty([one, two])
        XCTAssertEqual(freed, before)
        XCTAssertEqual(TemporaryFiles.size(of: [one, two]), 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: one.path), "the folders stay for the next copies")
        XCTAssertEqual(TemporaryFiles.empty([one, two]), 0, "a second press frees nothing")
        XCTAssertFalse(TemporaryFiles.formatted(1_500_000).isEmpty)
    }

    func testSmallCopiesAreStoredAndReadBackAtTheCardSize() throws {
        let folder = try temporaryFolder()
        let file = folder.appendingPathComponent("copy.jpg")
        PreviewDiskCache.write(try picture(width: 1200, height: 750, alpha: false), to: file)
        let read = try XCTUnwrap(PreviewDiskCache.read(file, maxPixel: 640))
        XCTAssertEqual(max(read.width, read.height), 640)
        let transparent = folder.appendingPathComponent("alpha.jpg")
        PreviewDiskCache.write(try picture(width: 64, height: 64, alpha: true), to: transparent)
        XCTAssertFalse(FileManager.default.fileExists(atPath: transparent.path), "JPEG can't keep transparency")
    }

    func testSmallCopyNamesFollowTheFileAndSize() throws {
        let folder = try temporaryFolder()
        let source = folder.appendingPathComponent("wallpaper.png")
        try Data(repeating: 3, count: 10).write(to: source)
        let card = try XCTUnwrap(PreviewDiskCache.file(for: source, tier: 640))
        XCTAssertEqual(card, PreviewDiskCache.file(for: source, tier: 640))
        XCTAssertNotEqual(card, PreviewDiskCache.file(for: source, tier: 1600))
        XCTAssertNotEqual(card, PreviewDiskCache.file(for: source, tier: 640, kind: "poster"))
        try Data(repeating: 4, count: 20).write(to: source)
        XCTAssertNotEqual(card, PreviewDiskCache.file(for: source, tier: 640), "an edited file gets a new copy")
        XCTAssertNil(PreviewDiskCache.file(for: URL(string: "https://example.com/a.png")!, tier: 640))
    }

    func testCardsCompareOnlyWhatTheyShow() {
        let wallpaper = Wallpaper(title: "A", collection: "C", category: .abstract, kind: .staticImage,
                                  palette: WallpaperPalette(primary: "000000", secondary: "111111", accent: "222222"),
                                  variants: [WallpaperVariant(pixelWidth: 3840, pixelHeight: 2160, label: "")])
        func card(previewed: Bool, actions: WallpaperCardActions) -> WallpaperCardContent {
            WallpaperCardContent(wallpaper: wallpaper, isSelected: false, isPreviewed: previewed, isAssigned: false,
                                 shownOn: [], isNew: false, pickState: nil, actions: actions)
        }
        let one = WallpaperCardActions(select: {}, quickLook: {}, toggleFavorite: {}, toggleSelection: {})
        let two = WallpaperCardActions(select: { print("x") }, quickLook: {}, toggleFavorite: {}, toggleSelection: {})
        XCTAssertEqual(card(previewed: false, actions: one), card(previewed: false, actions: two), "new closures are not a change")
        XCTAssertNotEqual(card(previewed: false, actions: one), card(previewed: true, actions: one))
    }
}
