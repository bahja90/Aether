import AppKit
import XCTest
@testable import Aether

/// 0.64.12: entering a name (clock greeting, Studio artist name) ends with Return or a click
/// elsewhere, stops editing and shows a confirmation.
final class Release06412Tests: XCTestCase {
    func testTypedNameIsTidiedAndLimited() {
        XCTAssertEqual(CommitTextField.committedValue("  Mohamed \n", limit: 30), "Mohamed")
        XCTAssertEqual(CommitTextField.committedValue("   ", limit: 30), "")
        let long = String(repeating: "a", count: 40)
        XCTAssertEqual(CommitTextField.committedValue(long, limit: ClockSettings.greetingNameLimit).count, 30)
    }

    func testGreetingUsesTheSameLimitAsTheField() {
        var clock = ClockSettings()
        clock.greetingName = "  " + String(repeating: "b", count: 45) + "  "
        XCTAssertEqual(clock.safeGreetingName.count, ClockSettings.greetingNameLimit)
    }

    func testOnlyAClickOutsideTheFieldEndsEditing() {
        let field = NSRect(x: 0, y: 0, width: 240, height: 22)
        XCTAssertFalse(EndEditingOnOutsideClick.shouldEndEditing(clickInField: NSPoint(x: 10, y: 10), fieldBounds: field))
        XCTAssertTrue(EndEditingOnOutsideClick.shouldEndEditing(clickInField: NSPoint(x: 300, y: 10), fieldBounds: field))
        XCTAssertTrue(EndEditingOnOutsideClick.shouldEndEditing(clickInField: NSPoint(x: 10, y: -40), fieldBounds: field))
    }

    func testConfirmationsAreTranslated() throws {
        let keys = ["Name saved", "Name removed", "Artist name saved", "Artist name removed"]
        for language in ["de", "ar", "fr", "es", "tr", "ja"] {
            let url = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Sources/Aether/Resources/\(language).lproj/Localizable.strings")
            let data = try Data(contentsOf: url)
            let table = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
            for key in keys { XCTAssertNotNil(table[key], "\(language): \(key)") }
        }
    }
}
