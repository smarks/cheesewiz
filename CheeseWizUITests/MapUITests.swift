import XCTest

/// The map on a cheese's page, as it is at the width of the device.
final class MapUITests: BookTestCase {
    /// The words are the only trace of a region that the map leaves out, and of the names of
    /// regions whose joined pin cannot be parted.
    @MainActor
    func testRegionsWithoutANamedPinAreNamedUnderTheMap() {
        launch(.regions)
        expect(nameField, toRead: "Alpine wheel")
        expect(
            element("region-map"), toRead: "Map of Mexico; Savoie, France; Tasmania, Australia"
        )
        expectNote("Too far from the others to show with them: Tasmania, Australia")
        keepScreenshot(named: "Regions far apart")

        press(button("next-page"))
        expect(nameField, toRead: "Cave blue")
        expectNote("Close together: Aveyron, France; Roquefort, France")
        keepScreenshot(named: "Regions on one spot")
    }

    /// With animations: iOS 26 lays out what moves away from the main thread, and that once
    /// ended the app here.
    @MainActor
    func testTheMapIsAsLargeEachTimeItIsEnlarged() {
        launch(.regions, animates: true)
        let map = element("region-map")
        let picture = element("page-picture")
        func enlarge() {
            press(button("enlarge-map"))
            wait(until: "the map has the picture's place") { !picture.exists }
        }
        /// Its height once two looks in a row have found the same.
        func height() -> CGFloat {
            var last: CGFloat = 0
            wait(until: "the map keeps its height") {
                let before = last
                last = map.frame.height
                return last == before
            }
            return last
        }
        scrollIntoReach(button("enlarge-map"))
        let small = height()
        enlarge()
        let large = height()
        XCTAssertGreaterThan(large, small)
        keepScreenshot(named: "Map enlarged")
        press(button("enlarge-map"))
        wait(until: "the picture is back") { picture.exists }
        wait(until: "the map is as small as it was") { abs(map.frame.height - small) < 1 }
        enlarge()
        wait(until: "it is as large as before") { abs(map.frame.height - large) < 1 }
    }

    @MainActor
    private func expectNote(_ words: String) {
        wait(until: "the page says: \(words)") { app.staticTexts[words].firstMatch.exists }
    }
}
