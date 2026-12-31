import XCTest

final class SearchUITests: BookTestCase {
    @MainActor
    func testACheeseIsFoundByAWordWithoutItsAccentAndTurnedTo() {
        launch(.cheeses)
        search(for: "comte")
        expect(button("search-result"), toRead: "Comté")
        XCTAssertEqual(app.buttons.matching(identifier: "search-result").count, 1)
        keepScreenshot(named: "Search")
        press(button("search-result"))
        expect(nameField, toRead: "Comté")
        expect(position, toRead: "page 2 of 4")
        wait(until: "the rows are gone") { !button("search-result").exists }
    }

    @MainActor
    func testARowThatIsNotTheFirstTurnsToItsOwnCheese() {
        launch(.cheeses)
        search(for: "m")
        let rows = app.buttons.matching(identifier: "search-result")
        wait(until: "several cheeses are found") { rows.count > 2 }
        let last = rows.element(boundBy: rows.count - 1)
        let name = last.label
        XCTAssertNotEqual(name, rows.firstMatch.label)
        press(last)
        expect(nameField, toRead: name)
    }

    /// Its page is the one already open.
    @MainActor
    func testANameStillBeingTypedIsFound() {
        launch(.cheeses, inLargestText: true)
        press(button("new-cheese-button"))
        type("Zamorano", into: nameField)
        #if os(iOS)
            // Where the bar has no room for it, iOS puts it in a menu.
            XCTAssertTrue(button("editing-done").exists)
        #endif
        keepScreenshot(named: "Bar while typing")
        search(for: "zam")
        expect(button("search-result"), toRead: "Zamorano")
        press(button("search-result"))
        wait(until: "the rows are gone") { !button("search-result").exists }
        expect(nameField, toRead: "Zamorano")
        expect(position, toRead: "page 5 of 5 · last page")
    }

    @MainActor
    func testASearchThatFindsNothingSaysSoAndLeavesThePage() {
        launch(.cheeses)
        search(for: "gouda")
        expect(element("search-nothing"), toRead: "Nothing in the book matches “gouda”.")
        keepScreenshot(named: "Search finds nothing")
        press(button("search-clear"))
        wait(until: "it no longer says so") { !element("search-nothing").exists }
        keepScreenshot(named: "Search with nothing typed")
        if button("search-cancel").exists { press(button("search-cancel")) }
        expect(position, toRead: "page 1 of 4 · first page")
    }

    #if os(iOS)
        /// It would bring the keyboard, which covers the arrows of the page.
        @MainActor
        func testTheCursorDoesNotComeBackAfterASearchOrAfterContents() {
            launch(.cheeses)
            press(descriptionField)
            type("Soft. ", into: descriptionField)
            press(button("contents-button"))
            press(button("back-to-page"))
            press(button("next-page"))
            expect(position, toRead: "page 2 of 4")

            // An iPad has the box in the bar instead, which takes the cursor.
            guard button("search-button").exists else { return }
            press(descriptionField)
            type("Firm. ", into: descriptionField)
            press(button("search-button"))
            press(button("search-cancel"))
            press(button("next-page"))
            expect(position, toRead: "page 3 of 4")
        }
    #endif
}

extension BookTestCase {
    /// Types into the box in the bar, or on iPhone into the field that its button opens.
    @MainActor
    func search(for words: String) {
        wait(until: "the bar has a search") {
            button("search-button").exists || element("search-field").exists
        }
        if button("search-button").exists {
            press(button("search-button"))
        } else {
            press(element("search-field"))
        }
        type(words, into: element("search-field"))
    }
}
