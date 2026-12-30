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

    @MainActor
    private func expectNote(_ words: String) {
        wait(until: "the page says: \(words)") { app.staticTexts[words].firstMatch.exists }
    }
}
