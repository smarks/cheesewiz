import XCTest

/// How long the other tests wait. The app is not opened.
final class PatienceTests: BookTestCase {
    @MainActor
    func testALookThatOutlastsTheLimitIsNotTheLast() {
        patience = 0.1
        var looks = 0
        let cameTrue = comesTrue {
            looks += 1
            if looks == 1 { Thread.sleep(forTimeInterval: 0.3) }
            return looks > 1
        }
        XCTAssertTrue(cameTrue)
    }

    @MainActor
    func testWhatNeverComesTrueEnds() {
        patience = 0.1
        XCTAssertFalse(comesTrue { false })
    }
}
