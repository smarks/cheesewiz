import XCTest

/// The logs of a cheese: its tastings, and its batches with their journals.
final class LogTests: BookTestCase {
    @MainActor
    func testATastingIsWrittenCountedKeptAndDeleted() {
        launch(.newOnDisk)
        expect(element("summary"), toRead: "Rated 5 out of 5, 1 tasting, 0 makes")
        openLog("tasting-count")
        expect(element("page-title"), toRead: "Tastings · Brie de Meaux")

        press(button("add-tasting"))
        // The new entry has the cursor with no press on its field; so has a new note below.
        type("Saturday market", into: element("tasting-bought"))
        edit(element("tasting-notes"))
        type("Runny in the middle.", into: element("tasting-notes"))
        endTyping()
        rate(2)
        expect(element("rating"), toRead: "2 out of 5")
        // A press does nothing to it for VoiceOver, which must not call it a button.
        XCTAssertEqual(element("rating").elementType, .staticText)
        keepScreenshot(named: "Tastings")
        goBack()
        expect(element("summary"), toRead: "Rated 3.5 out of 5, 2 tastings, 0 makes")

        app.terminate()
        launch(.keptOnDisk)
        expect(element("summary"), toRead: "Rated 3.5 out of 5, 2 tastings, 0 makes")
        openLog("tasting-count")
        expect(element("tasting-bought"), toRead: "Saturday market")
        expect(element("tasting-notes"), toRead: "Runny in the middle.")
        expect(element("rating"), toRead: "2 out of 5")
        // The star that is the rating takes it away.
        rate(2)
        expect(element("rating"), toRead: "Not rated")

        press(button("delete-entry"))
        let question = "Delete the tasting of "
        let asked = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", question, question)
        )
        wait(until: "a question is asked") { asked.firstMatch.exists }
        press(app.buttons["Cancel"].firstMatch)
        expect(element("tasting-bought"), toRead: "Saturday market")
        // With the cursor in the entry that goes.
        edit(element("tasting-notes"))
        type("Gone. ", into: element("tasting-notes"))
        press(button("delete-entry"))
        keepScreenshot(named: "Deleting a tasting")
        press(app.buttons["Delete"].firstMatch)
        expect(element("rating"), toRead: "5 out of 5")
        goBack()
        expect(element("summary"), toRead: "Rated 5 out of 5, 1 tasting, 0 makes")
    }

    @MainActor
    func testABatchIsWrittenWithItsJournalAndVerdictKeptAndDeleted() {
        launch(.newOnDisk)
        press(button("next-page"))
        expect(nameField, toRead: "Comté")
        openLog("make-count")
        expect(element("page-title"), toRead: "Makes · Comté")

        press(button("add-batch"))
        edit(element("milk-source"))
        type("Raw cow", into: element("milk-source"))
        endTyping()
        choose("Alpine tomme", in: element("batch-recipe"))
        wait(until: "the recipe can be opened") { button("open-recipe").exists }
        press(button("add-note"))
        type("Pressed overnight.", into: element("journal-text"))
        endTyping()
        keepScreenshot(named: "Batch")
        scrollIntoReach(button("open-recipe"))
        press(button("open-recipe"))
        expect(element("recipe-name"), toRead: "Alpine tomme")
        goBack()
        wait(until: "the batch is back") { button("open-recipe").isHittable }
        // The new note has had the cursor, and does not ask for it again.
        XCTAssertFalse(checkMark.exists)
        scrollIntoReach(button("opened-today"))
        press(button("opened-today"))
        rate(4)
        edit(element("verdict-notes"))
        type("Supple.", into: element("verdict-notes"))
        endTyping()
        keepScreenshot(named: "Verdict")
        goBack()
        expectBatch("Alpine tomme, Less than a day, opened", isListed: true)
        keepScreenshot(named: "Makes")
        goBack()
        expect(element("summary"), toRead: "Rated 4 out of 5, 4 tastings, 3 makes")

        app.terminate()
        launch(.keptOnDisk)
        expect(element("summary"), toRead: "Rated 4 out of 5, 4 tastings, 3 makes")
        openLog("make-count")
        press(app.buttons.matching(identifier: "batch-row").firstMatch)
        expect(element("milk-source"), toRead: "Raw cow")
        expect(element("batch-recipe"), toRead: "Alpine tomme")
        expect(element("journal-text"), toRead: "Pressed overnight.")
        scrollIntoReach(element("verdict-notes"))
        expect(element("rating"), toRead: "4 out of 5")
        expect(element("verdict-notes"), toRead: "Supple.")

        scrollIntoReach(button("delete-batch"))
        press(button("delete-batch"))
        press(app.buttons["Delete"].firstMatch)
        expect(element("page-title"), toRead: "Makes · Comté")
        expectBatch("Alpine tomme, Less than a day, opened", isListed: false)
        goBack()
        expect(element("summary"), toRead: "Rated 4 out of 5, 4 tastings, 2 makes")
    }

    #if os(iOS)
        /// It would bring the keyboard, which covers the arrows of the page.
        @MainActor
        func testTheCursorDoesNotComeBackFromAScreenOpenedInTheMiddleOfTyping() {
            // Without the movements the cursor stays away by itself.
            launch(.recipes, animates: true)
            edit(descriptionField)
            type("Soft. ", into: descriptionField)
            scrollIntoReach(button("make-count"))
            press(button("make-count"))
            press(button("batch-row"))
            edit(element("milk-source"))
            type("Raw ", into: element("milk-source"))
            scrollIntoReach(button("open-recipe"))
            press(button("open-recipe"))
            wait(until: "the recipe is open") { element("recipe-name").exists }

            goBack()
            wait(until: "the batch is back") { button("open-recipe").isHittable }
            // A press waits for the page to come to rest.
            press(element("page-title"))
            XCTAssertFalse(checkMark.exists)
            goBack()
            expect(element("page-title"), toRead: "Makes · Brie de Meaux")
            goBack()
            wait(until: "the page is back") { button("make-count").isHittable }
            press(button("next-page"))
            expect(position, toRead: "page 2 of 4")
        }

        /// The Mac's picker is typed into, and has no calendar to open.
        @MainActor
        func testThePageFollowsATastingToTheDateItIsGiven() throws {
            launch(.cheeses)
            press(button("next-page"))
            expect(nameField, toRead: "Comté")
            openLog("tasting-count")
            let margin = button("delete-entry").frame.minX

            press(app.datePickers.firstMatch)
            press(app.buttons["Previous Month"].firstMatch)
            press(app.buttons.matching(NSPredicate(format: "label ENDSWITH ' 15'")).firstMatch)
            press(app.buttons["PopoverDismissRegion"].firstMatch)

            let calendar = Calendar.current
            var month = calendar.dateComponents([.year, .month], from: .now)
            month.month = try XCTUnwrap(month.month) - 1
            month.day = 15
            let chosen = try XCTUnwrap(calendar.date(from: month))
            let day = chosen.formatted(date: .abbreviated, time: .omitted)
            let moved = app.buttons["Delete the tasting of \(day)"].firstMatch
            wait(until: "the tasting of \(day) is in view") { moved.exists && moved.isHittable }
            keepScreenshot(named: "Another date")
            XCTAssertEqual(moved.frame.minX, margin, accuracy: 1, "the page moved sideways")
        }
    #endif
}

extension BookTestCase {
    /// Opens the tastings or the makes from the foot of the page.
    @MainActor
    fileprivate func openLog(_ identifier: String) {
        scrollIntoReach(button(identifier))
        press(button(identifier))
    }

    /// Presses one of the five stars, which are one element: the only ones on the screen, or
    /// those with this name.
    @MainActor
    func rate(_ stars: Int, named name: String? = nil) {
        let rating = rating(named: name)
        wait(until: "there are stars to press") { rating.exists }
        let star = rating.coordinate(
            withNormalizedOffset: CGVector(dx: (Double(stars) - 0.5) / 5, dy: 0.5)
        )
        #if os(macOS)
            star.click()
        #else
            star.tap()
        #endif
    }

    @MainActor
    func rating(named name: String?) -> XCUIElement {
        let ratings = app.descendants(matching: .any).matching(identifier: "rating")
        guard let name else { return ratings.firstMatch }
        return ratings.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    /// A row is read as its parts, one after the other.
    @MainActor
    fileprivate func expectBatch(_ words: String, isListed: Bool) {
        let rows = app.buttons.matching(identifier: "batch-row")
        wait(until: "a batch is listed") { rows.firstMatch.exists }
        let named = rows.matching(NSPredicate(format: "label CONTAINS %@", words))
        wait(until: "“\(words)” is \(isListed ? "" : "not ")listed") {
            (named.count == 1) == isListed
        }
    }
}
