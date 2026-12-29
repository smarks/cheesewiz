import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsTheThemedPlaceholderPage() {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Without this the Mac may reopen the windows of an earlier run.
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()

        let title = app.staticTexts["placeholder-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        XCTAssertEqual(title.displayedText, "A book of cheeses")
        XCTAssertEqual(app.staticTexts["placeholder-theme"].displayedText, "Notebook")

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Launch"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}

extension XCUIElement {
    /// A static text's words: iOS reports them as the label, macOS as the value.
    @MainActor
    var displayedText: String {
        label.isEmpty ? (value as? String ?? "") : label
    }
}
