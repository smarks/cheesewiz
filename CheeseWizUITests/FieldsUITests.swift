import XCTest

/// Saved texts that wait for their pencil, and what stands beside it.
final class FieldsUITests: BookTestCase {
    @MainActor
    func testATextOpensByItsPencilAndTheChangeIsPutBack() {
        launch(.newOnDisk, savesAtPauses: false)
        let field = descriptionField
        wait(until: "the page is open") { field.exists }
        let before = text(in: field)
        let (undo, redo) = (button("undo-cheese-description"), button("redo-cheese-description"))
        keepScreenshot(named: "Fields 1 at rest")

        // A touch on the words is for the page.
        press(field)
        XCTAssertFalse(checkMark.exists)
        XCTAssertFalse(undo.exists)
        #if os(iOS)
            XCTAssertFalse(app.keyboards.firstMatch.exists)
        #endif

        expect(button("edit-cheese-description"), toRead: "Edit description")
        edit(field)
        expect(checkMark, toRead: "Finish editing description")
        XCTAssertFalse(undo.exists, "there is nothing to put back yet")
        type("Soft", into: field)
        expect(undo, toRead: "Undo changes to description")
        keepScreenshot(named: "Fields 2 open")
        let after = text(in: field)
        XCTAssertNotEqual(after, before)

        // The field stays open, and the typing goes on.
        press(undo)
        wait(until: "the old text is back") { text(in: field) == before }
        press(redo)
        wait(until: "the new text is back") { text(in: field) == after }
        type("", into: field)

        press(checkMark)
        waitUntilTypingEnds(in: field)
        XCTAssertFalse(checkMark.exists)
        XCTAssertEqual(text(in: field), after)
        keepScreenshot(named: "Fields 3 left, with Undo")
        press(undo)
        wait(until: "the old text is back at rest") { text(in: field) == before }
        expect(redo, toRead: "Redo changes to description")
        XCTAssertFalse(undo.exists)

        #if os(iOS)
            // What Undo put back is on the disk, though no pause has saved it.
            leaveAndEndTheApp()
            launch(.keptOnDisk, savesAtPauses: false)
            wait(until: "the old text was kept") { field.exists && text(in: field) == before }
            XCTAssertFalse(redo.exists)
        #endif
    }

    @MainActor
    func testTurningThePageKeepsTheTextAndForgetsTheOldOne() {
        // Without its animations an iPad's keyboard can crash the app as Return puts it away.
        launch(.cheeses, animates: true)
        expect(nameField, toRead: "Brie de Meaux")
        edit(nameField)
        type("x\n", into: nameField)
        waitUntilTypingEnds(in: nameField)
        let name = text(in: nameField)
        XCTAssertTrue(button("undo-cheese-name").exists)
        press(button("tasting-count"))
        goBack()
        wait(until: "Undo is still there after a screen over the page") {
            button("undo-cheese-name").exists
        }
        press(button("next-page"))
        expect(nameField, toRead: "Comté")
        press(button("previous-page"))
        wait(until: "the page is back") { text(in: nameField) == name }
        XCTAssertFalse(button("undo-cheese-name").exists)
    }

    #if os(iOS)
        /// A long text pushes the check mark beside it out of sight on a phone, and then the
        /// bar has one. There are never two to see, and never none.
        @MainActor
        func testTheBarHasTheCheckMarkOnceTheFieldsOwnIsOutOfSight() {
            launch(.cheeses, inLargestText: true, animates: true)
            scrollIntoReach(button("edit-cheese-description"))
            edit(descriptionField)
            type("", into: descriptionField)
            for line in 1...10 {
                app.typeText("\nLine \(line)")
                wait(until: "there is one check mark after line \(line)") {
                    [button("editing-done"), button("finish-cheese-description")]
                        .count(where: isInSight) == 1
                }
            }
            // An iPad has room for the ten lines and what stands above them.
            let isPhone = UIDevice.current.userInterfaceIdiom == .phone
            XCTAssertEqual(button("editing-done").exists, isPhone)
            keepScreenshot(named: "Check mark after ten lines")
            press(checkMark)
            waitUntilTypingEnds(in: descriptionField)
            // All ten lines are on the page, however long it is.
            XCTAssertTrue(text(in: descriptionField).contains("Line 10"))
            XCTAssertGreaterThan(descriptionField.frame.height, 11 * 50)
        }

        @MainActor
        func testTheButtonsAreInReachInTheLargestText() {
            launch(.cheeses, inLargestText: true)
            wait(until: "the page is open") { nameField.exists }
            keepScreenshot(named: "Fields 4 largest text")
            for name in ["cheese-name", "cheese-description"] {
                if !button("edit-\(name)").isHittable { scrollIntoReach(button("edit-\(name)")) }
                edit(element(name))
                type("Soft", into: element(name))
                keepScreenshot(named: "Fields 5 largest text, \(name) open")
                endTyping()
                waitUntilTypingEnds(in: element(name))
                if !button("undo-\(name)").isHittable { scrollIntoReach(button("undo-\(name)")) }
                for control in [button("undo-\(name)"), button("edit-\(name)")] {
                    XCTAssertTrue(app.windows.firstMatch.frame.contains(control.frame))
                    XCTAssertGreaterThanOrEqual(control.frame.width, 44)
                    XCTAssertGreaterThanOrEqual(control.frame.height, 44)
                }
            }
        }

        /// Clear of the bar above and of the keyboard.
        @MainActor
        private func isInSight(_ button: XCUIElement) -> Bool {
            guard button.exists else { return false }
            if button.identifier == "editing-done" { return true }
            let bar = app.navigationBars.firstMatch.frame.maxY
            return button.frame.midY > bar && button.frame.midY < footOfSight + 60
        }
    #endif

    /// The words of a text, at rest and open: both have them as the value.
    @MainActor
    private func text(in field: XCUIElement) -> String { field.value as? String ?? "" }
}
