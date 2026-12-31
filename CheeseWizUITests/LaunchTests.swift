import XCTest

/// What the app opens on. These also run on the iPad.
final class LaunchTests: BookTestCase {
    @MainActor
    func testTheAppOpensOnHomeWhoseRowsTurnToTheirPages() {
        launch(.cheeses, opensAtPage: false)
        expect(element("page-title"), toRead: "CheeseWiz")
        expect(element("home-counts"), toRead: "4 cheeses · 3 rated · 3 tasted · 2 made")
        XCTAssertFalse(nameField.exists)
        // Nothing was read yet.
        XCTAssertFalse(button("continue-button").exists)
        keepScreenshot(named: "First launch on Home")

        // The best of the ratings.
        press(button("rated-cheese"))
        expect(nameField, toRead: "Brie de Meaux")
        expect(position, toRead: "page 1 of 4 · first page")
        XCTAssertFalse(button("previous-page").isEnabled)
        XCTAssertTrue(button("next-page").isEnabled)
        expect(element("summary"), toRead: "Rated 5 out of 5, 1 tasting, 0 makes")
        expect(element("values-milk"), toRead: "Cow")
        XCTAssertEqual(nameField.label, "Name")
        XCTAssertEqual(descriptionField.label, "Description")
        keepScreenshot(named: "First page")

        press(button("home-button"))
        expect(element("page-title"), toRead: "CheeseWiz")
        expect(button("continue-button"), toRead: "Continue: Brie de Meaux")
        XCTAssertFalse(nameField.exists)
    }

    @MainActor
    func testScreensAndPagesLeadBackToWhereTheyWereOpenedFromAndHome() {
        launch(.cheeses, opensAtPage: false)
        scrollIntoReach(button("latest-tasting"))
        press(button("latest-tasting"))
        wait(until: "the tastings are open") { button("add-tasting").exists }
        goBack(to: "Home")
        expectHome()

        press(button("contents-button"))
        press(app.buttons["Comté"].firstMatch)
        expect(nameField, toRead: "Comté")
        press(button("next-page"))
        expect(nameField, toRead: "Mozzarella di Bufala Campana")
        scrollIntoReach(button("tasting-count"))
        press(button("tasting-count"))
        expect(element("page-title"), toRead: "Tastings · Mozzarella di Bufala Campana")
        keepScreenshot(named: "Home and Back over a page")
        goBack(to: "Mozzarella di Bufala Campana")
        // The arrow was no step on the way.
        goBack(to: "Contents")
        expect(element("page-title"), toRead: "Contents")
        press(app.buttons["Comté"].firstMatch)
        expect(nameField, toRead: "Comté")
        goHome()
    }

    @MainActor
    func testAfterARelaunchContinueLeadsToThePageLastRead() {
        launch(.newOnDisk, opensAtPage: false)
        press(button("rated-cheese"))
        press(button("next-page"))
        expect(nameField, toRead: "Comté")
        press(button("contents-button"))
        expect(element("page-title"), toRead: "Contents")
        #if os(iOS)
            leaveAndEndTheApp()
        #endif

        launch(.keptOnDisk, opensAtPage: false)
        expect(element("page-title"), toRead: "CheeseWiz")
        expect(button("continue-button"), toRead: "Continue: Comté")
        keepScreenshot(named: "Relaunch on Home")
        press(button("continue-button"))
        expect(nameField, toRead: "Comté")
    }

    #if os(iOS)
        /// Only a fresh start opens on Home.
        @MainActor
        func testAnAppThatWasInTheBackgroundStaysWhereItWas() {
            launch(.cheeses)
            press(button("next-page"))
            expect(nameField, toRead: "Comté")
            XCUIDevice.shared.press(.home)
            wait(until: "the app is left") { app.state != .runningForeground }
            app.activate()
            expect(nameField, toRead: "Comté")
            XCTAssertFalse(element("home-counts").exists)
        }
    #endif

    /// The cheeses are those the app ships, so only their number is looked at.
    @MainActor
    func testAFirstLaunchFillsTheBook() {
        launch(.firstLaunch, opensAtPage: false)
        expect(element("home-counts"), toRead: "40 cheeses · none rated yet")
        XCTAssertTrue(element("no-ratings").exists)
        XCTAssertFalse(element("trouble").exists)
        keepScreenshot(named: "Filled book")

        // A familiar cheese leads to where it can be rated.
        press(button("cheese-to-rate"))
        wait(until: "its tastings are open") { button("add-tasting").exists }
        goBack()
        expect(element("home-counts"), toRead: "40 cheeses · none rated yet")

        scrollIntoReach(button("browse-all"))
        press(button("browse-all"))
        expect(element("contents-count"), toRead: "40 cheeses")
        keepScreenshot(named: "Filled Contents")
        press(button("contents-entry"))
        expect(position, toRead: "page 1 of 40 · first page")
    }

    /// Without the trouble above it, this would look like a book that is meant to be empty.
    @MainActor
    func testAFirstLaunchThatCannotFillTheBookSaysSoUntilItCan() {
        launch(.unfilled, opensAtPage: false)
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
    func testAnEmptyBookSaysSoOnHomeAndInContents() {
        launch(.empty, opensAtPage: false)
        expect(
            element("home-empty"),
            toRead: "The book is empty. A new cheese makes its first page."
        )
        XCTAssertTrue(button("first-cheese-button").exists)
        XCTAssertFalse(button("continue-button").exists)
        keepScreenshot(named: "Empty book")

        press(button("contents-button"))
        expect(element("page-title"), toRead: "Contents")
        expect(
            element("contents-count"),
            toRead: "The book is empty. A new cheese makes its first page."
        )
        expect(button("back-button"), toRead: "Back to Home")
        keepScreenshot(named: "Empty Contents")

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
