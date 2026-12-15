import XCTest
@testable import CubeScrambler

@MainActor
final class SpeedTests: XCTestCase {

    func testSpeedLabelsReadCleanly() {
        XCTAssertEqual(ContentView.speedLabel(1), "1\u{00D7}")
        XCTAssertEqual(ContentView.speedLabel(0.5), "0.5\u{00D7}")
        XCTAssertEqual(ContentView.speedLabel(0.25), "0.25\u{00D7}")
        XCTAssertEqual(ContentView.speedLabel(2), "2\u{00D7}")
    }

    /// Normal speed is the pace the app had before the setting existed.
    func testNormalSpeedIsInRange() {
        XCTAssertTrue(Store.speedRange.contains(1))
        XCTAssertEqual(CubeSceneController().speed, 1)
    }
}
