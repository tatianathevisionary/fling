import XCTest
@testable import FlingKit

final class PairingCodeTests: XCTestCase {
    func test_keeps_hex_upper_case_and_six_at_most() {
        XCTAssertEqual(PairingCode.clean("a1b2c3d4"), "A1B2C3")
        XCTAssertEqual(PairingCode.clean(" 0f-9e "), "0F9E")
    }

    func test_russian_layout_letters_map_back() {
        XCTAssertEqual(PairingCode.clean("фисвуа"), "ABCDEF")
    }

    /// "ß" upper-cases to "SS"; building a Character from that crashed the app.
    func test_letters_that_upper_case_to_two_do_not_crash() {
        XCTAssertEqual(PairingCode.clean("ß1"), "1")
        XCTAssertEqual(PairingCode.clean("ﬁ2ŉ3"), "F23")   // "ﬁ" → "FI": the F is a hex digit
    }
}
