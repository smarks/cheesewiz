import XCTest

final class CheesePageTests: BookTestCase {
    @MainActor
    func testPagesTurnUntilEachEndOfTheBook() {
        launch(.cheeses)
        expect(position, toRead: "page 1 of 4 · first page")
        press(button("next-page"))
        expect(nameField, toRead: "Comté")
        expect(position, toRead: "page 2 of 4")
        XCTAssertTrue(button("previous-page").isEnabled)

        press(button("next-page"))
        expect(position, toRead: "page 3 of 4")
        press(button("next-page"))
        expect(nameField, toRead: "Roquefort")
        expect(position, toRead: "page 4 of 4 · last page")
        XCTAssertFalse(button("next-page").isEnabled)

        press(button("previous-page"))
        expect(nameField, toRead: "Mozzarella di Bufala Campana")
    }

    /// The app is ended without warning, and opens again on the same page.
    @MainActor
    func testAnEditedNameAndDescriptionAreThereAfterARelaunch() {
        launch(.newOnDisk)
        expect(nameField, toRead: "Brie de Meaux")
        press(button("next-page"))
        expect(nameField, toRead: "Comté")
        // One word, so this selects the whole name.
        edit(nameField)
        doublePress(nameField)
        type("Cheddar\n", into: nameField)
        expect(nameField, toRead: "Cheddar")
        expect(position, toRead: "page 2 of 4")

        press(button("next-page"))
        expect(nameField, toRead: "Mozzarella di Bufala Campana")
        edit(descriptionField)
        type("Best the day it is made.", into: descriptionField)
        keepScreenshot(named: "Typing")
        endTyping()
        press(button("previous-page"))
        expect(nameField, toRead: "Cheddar")

        app.terminate()
        launch(.keptOnDisk)
        expect(nameField, toRead: "Cheddar")
        press(button("next-page"))
        expect(descriptionField, toRead: "Best the day it is made.")
    }

    @MainActor
    func testANewCheeseIsNamedWithoutTouchingTheField() {
        launch(.cheeses)
        expect(nameField, toRead: "Brie de Meaux")
        press(button("new-cheese-button"))
        type("Gouda\n", into: nameField)
        expect(nameField, toRead: "Gouda")
        expect(position, toRead: "page 3 of 5")
    }

    #if os(iOS)
        /// The Mac's field takes no line break for Return.
        ///
        /// A double press selects the first word, and typing it again leaves the cursor
        /// after it, inside the name. At an end of the name a line break did no harm.
        @MainActor
        func testReturnInsideANameEndsTheTypingAndAddsNothing() {
            launch(.cheeses)
            expect(nameField, toRead: "Brie de Meaux")
            edit(nameField)
            nameField.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).doubleTap()
            type("Brie\n", into: nameField)
            waitUntilTypingEnds(in: nameField)
            XCTAssertEqual(nameField.value as? String, "Brie de Meaux")
        }

        /// `MacWindowTests` has the ways to leave the app on the Mac.
        @MainActor
        func testLeavingTheAppSavesWhatIsBeingTyped() {
            launch(.newOnDisk, savesAtPauses: false)
            press(button("new-cheese-button"))
            type("Gouda", into: nameField)
            leaveAndEndTheApp()
            launch(.keptOnDisk, savesAtPauses: false)
            expect(nameField, toRead: "Gouda")

            // And on a screen over the page.
            scrollIntoReach(button("tasting-count"))
            press(button("tasting-count"))
            press(button("add-tasting"))
            type("Market", into: element("tasting-bought"))
            leaveAndEndTheApp()
            launch(.keptOnDisk)
            scrollIntoReach(button("tasting-count"))
            press(button("tasting-count"))
            expect(element("tasting-bought"), toRead: "Market")
        }
    #endif

    /// The row about it stays, and leaves room for the page, however large its text is and
    /// whichever way the phone is held.
    @MainActor
    func testAFailedSaveIsShownAndCanBeAnsweredInTheLargestText() {
        launch(.fullDisk, inLargestText: true, animates: true)
        edit(nameField)
        type("s\n", into: nameField)
        expectRoomForTheTroubleAndThePage(named: "Trouble upright")
        press(button("trouble-remedy"))
        #if os(iOS)
            XCUIDevice.shared.orientation = .landscapeLeft
            expectRoomForTheTroubleAndThePage(named: "Trouble on its side")
        #endif
    }

    @MainActor
    private func expectRoomForTheTroubleAndThePage(named name: String) {
        let trouble = element("trouble")
        XCTAssertTrue(comesTrue { trouble.exists }, "no trouble is shown")
        // The bar lies over the page, and stays when the page has no room above it.
        wait(until: "the page has room") {
            nameField.frame.midY < button("next-page").frame.minY
        }
        keepScreenshot(named: name)
        let remedy = button("trouble-remedy")
        #if os(iOS)
            // It can be pressed as soon as its top edge shows, and has to show whole.
            for _ in 0..<10 where !isWholeAbovePage(remedy) { trouble.swipeUp(velocity: .slow) }
        #endif
        XCTAssertTrue(remedy.isHittable, "Try again cannot be reached")
        wait(until: "Try again is above the page") { isWholeAbovePage(remedy) }
        keepScreenshot(named: "\(name), scrolled")
    }

    @MainActor
    private func isWholeAbovePage(_ remedy: XCUIElement) -> Bool {
        remedy.isHittable && remedy.frame.maxY < nameField.frame.minY
    }

    @MainActor
    func testDeleteAsksFirstAndThenTurnsToTheNextPage() {
        launch(.cheeses)
        expect(nameField, toRead: "Brie de Meaux")
        scrollIntoReach(button("delete-cheese"))
        press(button("delete-cheese"))
        expect(element("Move “Brie de Meaux” to Deleted?"), toRead: "Move “Brie de Meaux” to Deleted?")
        keepScreenshot(named: "Delete asks")
        press(app.buttons["Cancel"].firstMatch)
        expect(position, toRead: "page 1 of 4 · first page")

        scrollIntoReach(button("delete-cheese"))
        press(button("delete-cheese"))
        press(app.buttons["Move to Deleted"].firstMatch)
        expect(nameField, toRead: "Comté")
        expect(position, toRead: "page 1 of 3 · first page")
    }

    @MainActor
    func testContentsTurnsToACheeseAndMarksThePageLeft() {
        launch(.cheeses)
        press(button("next-page"))
        expect(nameField, toRead: "Comté")
        press(button("contents-button"))
        expect(element("page-title"), toRead: "Contents")
        expect(element("contents-count"), toRead: "4 cheeses")
        let entries = app.buttons.matching(identifier: "contents-entry").allElementsBoundByIndex
        XCTAssertEqual(
            entries.map(\.label),
            ["Brie de Meaux", "Comté", "Mozzarella di Bufala Campana", "Roquefort"]
        )
        XCTAssertEqual(
            entries.map { $0.value as? String ?? "" },
            [
                "Île-de-France; Rated 5 out of 5",
                "Jura, France; Rated 4 out of 5; made; the page you came from",
                "Campania; Lazio; Puglia; Rated 4.5 out of 5; made",
                "Occitanie; not tasted",
            ]
        )
        keepScreenshot(named: "Contents")

        goBack()
        expect(nameField, toRead: "Comté")
        press(button("contents-button"))
        press(app.buttons["Roquefort"].firstMatch)
        expect(nameField, toRead: "Roquefort")
        expect(position, toRead: "page 4 of 4 · last page")
    }
}
