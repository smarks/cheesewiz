import XCTest

/// What the app opens on. These also run on the iPad.
final class LaunchTests: BookTestCase {
    @MainActor
    func testAFirstLaunchOpensOnPageOne() {
        launch(.cheeses)
        expect(nameField, toRead: "Brie de Meaux")
        expect(position, toRead: "page 1 of 4 · first page")
        XCTAssertFalse(button("previous-page").isEnabled)
        XCTAssertTrue(button("next-page").isEnabled)
        expect(element("summary"), toRead: "Rated 5 out of 5, 1 tasting, 0 makes")
        expect(element("values-milk"), toRead: "Cow")
        XCTAssertEqual(nameField.label, "Name")
        XCTAssertEqual(descriptionField.label, "Description")
        keepScreenshot(named: "First launch")
    }

    /// The cheeses are those the app ships, so only their number is looked at.
    @MainActor
    func testAFirstLaunchFillsTheBook() {
        launch(.firstLaunch)
        expect(position, toRead: "page 1 of 40 · first page")
        XCTAssertFalse(element("trouble").exists)
        keepScreenshot(named: "Filled book")
        press(button("contents-button"))
        expect(element("contents-count"), toRead: "40 cheeses")
        keepScreenshot(named: "Filled Contents")
    }

    /// Without the trouble above it, this would look like a book that is meant to be empty.
    @MainActor
    func testAFirstLaunchThatCannotFillTheBookSaysSoUntilItCan() {
        launch(.unfilled)
        let words = """
            The starter cheeses could not be added., A file that comes with the app is \
            missing. Installing the app again may put it back.
            """
        expect(element("trouble"), toRead: words)
        keepScreenshot(named: "Unfilled book")
        press(button("trouble-remedy"))
        expect(element("trouble"), toRead: words)
    }

    @MainActor
    func testAnEmptyBookOpensOnContents() {
        launch(.empty)
        expect(element("page-title"), toRead: "Contents")
        expect(
            element("contents-count"),
            toRead: "The book is empty. A new cheese makes its first page."
        )
        XCTAssertFalse(button("back-to-page").exists)
        keepScreenshot(named: "Empty book")

        press(button("first-cheese-button"))
        expect(position, toRead: "page 1 of 1 · only page")
        keepScreenshot(named: "New cheese")
    }

    @MainActor
    func testABookThatWillNotOpenSaysSoAndStaysThere() {
        launch(.noSuchBook)
        expect(element("page-title"), toRead: "The book could not be opened")
        press(app.buttons["Try again"].firstMatch)
        expect(element("page-title"), toRead: "The book could not be opened")
        XCTAssertFalse(button("new-cheese-button").exists)
        keepScreenshot(named: "Unreadable book")
    }
}
