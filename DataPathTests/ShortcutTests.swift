import XCTest
@testable import DataPath

final class ShortcutTests: XCTestCase {
    func testJSONRoundTripAndBadInput() {
        let s = Shortcut(keyCode: 2, modifiers: 256, display: "⌘D")
        XCTAssertEqual(Shortcut(json: s.json), s)
        XCTAssertNil(Shortcut(json: ""))
        XCTAssertNil(Shortcut(json: "nope"))
    }
}
