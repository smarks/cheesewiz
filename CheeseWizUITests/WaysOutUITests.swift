import XCTest

/// Home and Back, from each kind of screen. `LaunchTests` has a round trip for the iPad.
final class WaysOutUITests: BookTestCase {
    /// Down to the recipe that a batch followed, up again by Back, and out by Home.
    @MainActor
    func testTheScreensOfACheeseLeadBackByNameAndHome() {
        launch(.recipes)
        openFromPage("tasting-count", titled: "Tastings · Brie de Meaux")
        goBack(to: "Brie de Meaux")
        openFromPage("make-count", titled: "Makes · Brie de Meaux")
        press(button("batch-row"))
        wait(until: "the batch is open") { button("open-recipe").exists }
        let batch = element("page-title").label
        scrollIntoReach(button("open-recipe"))
        press(button("open-recipe"))
        wait(until: "the recipe is open") { element("recipe-name").exists }
        goBack(to: batch)
        wait(until: "the batch is back") { button("open-recipe").exists }
        goBack(to: "Makes · Brie de Meaux")
        goBack(to: "Brie de Meaux")

        openFromPage("recipe-count", titled: "Recipes · Brie de Meaux")
        press(button("recipe-tile"))
        wait(until: "the recipe is open") { element("recipe-name").exists }
        scrollIntoReach(app.buttons["Comté"].firstMatch)
        press(app.buttons["Comté"].firstMatch)
        expect(nameField, toRead: "Comté")
        // From a recipe to a page, and back to the recipe with the screens it was opened from.
        goBack(to: "Washed-rind tomme aged on spruce boards")
        wait(until: "the recipe is back") { element("recipe-name").exists }
        goBack(to: "Recipes · Brie de Meaux")
        press(button("recipe-tile"))
        wait(until: "the recipe is open") { element("recipe-name").exists }
        goHome()
        // Back opened that page again, so it is the one to go on with.
        expect(button("continue-button"), toRead: "Continue: Brie de Meaux")
    }

    @MainActor
    func testAPageLeadsBackToTheAtlasOrTheSearchItCameFrom() {
        launch(.firstLaunch, opensAtPage: false)
        press(button("contents-button"))
        press(app.buttons["Atlas"].firstMatch)
        press(app.buttons["Asturias, Spain"].firstMatch)
        press(app.buttons["Cabrales"].firstMatch)
        expect(nameField, toRead: "Cabrales")
        // The arrows are no step.
        press(button("next-page"))
        wait(until: "the page is turned") { nameField.exists && !reads(nameField, "Cabrales") }
        search(for: "gouda")
        press(app.buttons["Gouda"].firstMatch)
        expect(nameField, toRead: "Gouda")
        press(button("back-button"))
        wait(until: "the page searched from is back") { !reads(nameField, "Gouda") }
        goBack(to: "Contents")
        wait(until: "the Atlas is back") { app.buttons["Atlas"].firstMatch.exists }
        XCTAssertTrue(app.buttons["Atlas"].firstMatch.isSelected)
        goBack(to: "Home")
        expectHome()
    }

    /// The screens that lie over a page have what closes them for their Back.
    @MainActor
    func testWhatCoversAPageLeadsHomeAndLeavesNothingBehind() {
        launch(.photos)
        scrollIntoReach(button("values-milk"))
        press(button("values-milk"))
        expect(element("picker-title"), toRead: "Milk")
        keepScreenshot(named: "Picker with Home")
        press(button("home-from-cover"))
        expectHome()
        XCTAssertFalse(element("picker-title").exists)

        press(button("continue-button"))
        openFromPage("show-all-photos", titled: "Photos of Brie de Meaux")
        view(app.buttons.matching(identifier: "gallery-photo").firstMatch)
        keepScreenshot(named: "Viewer with Home")
        press(button("home-from-cover"))
        expectHome()
        XCTAssertFalse(element("viewer-picture").exists)

        #if os(iOS)
            press(button("continue-button"))
            // An iPad has the box in the bar instead.
            guard button("search-button").exists else { return }
            press(button("search-button"))
            type("comte", into: element("search-field"))
            keepScreenshot(named: "Search with Home")
            press(button("home-from-cover"))
            expectHome()
            XCTAssertFalse(element("search-field").exists)
        #endif
    }

    #if os(iOS)
        /// The Mac has Settings in a window of its own.
        @MainActor
        func testThePagesOfSettingsLeadBackByNameAndHome() {
            launch(.cheeses, opensAtPage: false)
            for row in ["starter-cheeses", "photo-credits", "privacy-policy"] {
                openSettingsRow(row)
                goBack(to: "Settings")
                expect(element("page-title"), toRead: "Settings")
                goBack(to: "Home")
                expectHome()
            }
            openSettingsRow("list-tag")
            press(button("value"))
            wait(until: "the value is open") { element("value-use").exists }
            goBack(to: "Tags")
            press(button("value"))
            wait(until: "the value is open") { element("value-use").exists }
            press(button("merge-value"))
            wait(until: "the other values are offered") { element("merge-search").exists }
            keepScreenshot(named: "Merge with Home")
            press(button("home-from-cover"))
            expectHome()
            XCTAssertFalse(element("merge-search").exists)
        }

        /// On Home nobody would ask, and the name would be lost without a word.
        @MainActor
        func testANameThatAnotherTagHasIsAskedAboutBeforeHomeIsOpened() {
            launch(.cheeses, opensAtPage: false)
            openSettingsRow("list-tag")
            press(app.buttons["favorite, 1 cheese"].firstMatch)
            let field = element("value-name")
            wait(until: "the name is there") { field.exists }
            // In the last letters, from where the cursor goes to the end of the word.
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            let delete = XCUIKeyboardKey.delete.rawValue
            type(String(repeating: delete, count: "favorite".count) + "summer", into: field)
            press(button("home-button"))
            expect(
                element("Merge “favorite” into “summer”?"),
                toRead: "Merge “favorite” into “summer”?"
            )
            press(app.buttons["Cancel"].firstMatch)
            goHome()
        }

        /// iOS has the swipe only with its own button.
        @MainActor
        func testASwipeFromTheEdgeStillGoesBack() {
            launch(.cheeses, animates: true)
            openFromPage("tasting-count", titled: "Tastings · Brie de Meaux")
            let edge = app.windows.firstMatch.coordinate(
                withNormalizedOffset: CGVector(dx: 0, dy: 0.5)
            )
            edge.press(
                forDuration: 0.05, thenDragTo: edge.withOffset(CGVector(dx: 300, dy: 0))
            )
            expect(nameField, toRead: "Brie de Meaux")
            // With nothing under it, the page stays and goes on taking presses.
            edge.press(
                forDuration: 0.05, thenDragTo: edge.withOffset(CGVector(dx: 300, dy: 0))
            )
            press(button("next-page"))
            expect(nameField, toRead: "Comté")
        }

        /// What it does has to be seen where no keyboard goes away with it.
        @MainActor
        func testTheCheckMarkNamesTheFieldAndEndsTheTyping() {
            launch(.cheeses)
            press(descriptionField)
            expect(button("editing-done"), toRead: "Finish editing description")
            keepScreenshot(named: "Description being typed")
            press(nameField)
            expect(button("editing-done"), toRead: "Finish editing name")
            keepScreenshot(named: "Name being typed")
            press(button("editing-done"))
            wait(until: "the check mark is gone") { !button("editing-done").exists }
            waitUntilTypingEnds(in: nameField)
        }

        @MainActor
        private func openSettingsRow(_ identifier: String) {
            press(button("settings-button"))
            wait(until: "Settings is open") { button("theme-plain").exists }
            scrollIntoReach(button(identifier))
            press(button(identifier))
            wait(until: "\(identifier) is open") { !button("theme-plain").exists }
        }
    #endif

    // MARK: Steps

    @MainActor
    private func openFromPage(_ identifier: String, titled title: String) {
        scrollIntoReach(button(identifier))
        press(button(identifier))
        expect(element("page-title"), toRead: title)
    }

    @MainActor
    private func view(_ photo: XCUIElement) {
        #if os(macOS)
            doublePress(photo)
        #else
            press(photo)
        #endif
        wait(until: "the viewer is open") { element("viewer-picture").exists }
    }

    @MainActor
    private func reads(_ element: XCUIElement, _ words: String) -> Bool {
        element.value as? String == words || element.label == words
    }
}

extension BookTestCase {
    /// Presses Back once it says that it leads there.
    @MainActor
    func goBack(to name: String) {
        expect(button("back-button"), toRead: "Back to \(name)")
        goBack()
    }

    @MainActor
    func goHome() {
        press(button("home-button"))
        expectHome()
    }

    /// Home has neither of the two.
    @MainActor
    func expectHome() {
        wait(until: "Home is open") {
            element("home-counts").exists && !button("back-button").exists
                && !button("home-button").exists
        }
    }
}
