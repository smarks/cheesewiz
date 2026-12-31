import XCTest

/// Settings as the reader works it, from the page's toolbar on iPhone and iPad and as a window
/// of its own on the Mac.
final class SettingsScreenTests: BookTestCase {
    @MainActor
    func testAChosenThemeIsThereAfterARelaunch() {
        launch(.newOnDisk)
        openSettings()
        XCTAssertFalse(button("theme-notebook").isEnabled)
        press(button("theme-plain"))
        wait(until: "Plain is in use") { !button("theme-plain").isEnabled }
        XCTAssertEqual(button("theme-plain").label, "Plain, In use")
        XCTAssertTrue(button("theme-notebook").isEnabled)
        keepScreenshot(named: "Settings in Plain")

        app.terminate()
        launch(.keptOnDisk)
        openSettings()
        wait(until: "Plain is still in use") { !button("theme-plain").isEnabled }
        XCTAssertTrue(button("theme-notebook").isEnabled)
    }

    /// Comté has the tags "favorite" and "holiday board", Mozzarella "summer" and three others.
    @MainActor
    func testATagIsRenamedMergedAndFoundOnThePageAndAnotherIsDeleted() {
        launch(.cheeses)
        openSettings()
        openRow("list-tag")
        press(value("favorite, 1 cheese"))
        rename(to: "best\n")
        waitUntilTypingEnds(in: element("value-name"))
        expect(element("value-name"), toRead: "best")
        expect(element("value-use"), toRead: "1 cheese uses it.")

        press(button("merge-value"))
        press(element("merge-search"))
        type("sum", into: element("merge-search"))
        press(button("merge-into"))
        expect(element("Merge “best” into “summer”?"), toRead: "Merge “best” into “summer”?")
        keepScreenshot(named: "Merge question")
        press(app.buttons["Merge"].firstMatch)
        expect(element("value-name"), toRead: "summer")
        expect(element("value-use"), toRead: "2 cheeses use it.")

        goBackInSettings()
        press(value("holiday board, 1 cheese"))
        press(button("delete-value"))
        expect(element("Delete “holiday board”?"), toRead: "Delete “holiday board”?")
        press(app.buttons["Delete"].firstMatch)
        // Back on the list, which no longer has it.
        wait(until: "the list is back") { value("summer, 2 cheeses").exists }
        XCTAssertFalse(value("holiday board, 1 cheese").exists)

        closeSettings()
        press(button("next-page"))
        expect(nameField, toRead: "Comté")
        wait(until: "the page has the tag") { tagNames == ["summer"] }
    }

    /// Return leaves the cursor in the field for the next.
    @MainActor
    func testValuesAreAddedOneAfterAnother() {
        launch(.cheeses)
        openSettings()
        openRow("list-tag")
        let field = element("new-value")
        press(field)
        for name in ["alpha", "beta"] {
            type("\(name)\n", into: field)
            wait(until: "\(name) is in the list") { value("\(name), 0 cheeses").exists }
        }
        // With nothing in the field Return ends the typing.
        type("\n", into: field)
        waitUntilTypingEnds(in: field)
    }

    /// By going back and by leaving the app, without Return. A name that another tag has is
    /// asked about at Return, or else on the list that the reader comes back to.
    @MainActor
    func testANameIsKeptHoweverItsPageIsLeft() {
        launch(.newOnDisk)
        openSettings()
        openRow("list-tag")
        press(value("favorite, 1 cheese"))
        rename(to: "best")
        goBackInSettings()
        press(value("best, 1 cheese"))

        rename(to: "summer\n")
        expect(element("Merge “best” into “summer”?"), toRead: "Merge “best” into “summer”?")
        press(app.buttons["Cancel"].firstMatch)
        expect(element("value-name"), toRead: "best")
        rename(to: "summer")
        goBackInSettings()
        press(app.buttons["Merge"].firstMatch)
        press(value("summer, 2 cheeses"))

        #if os(iOS)
            rename(to: "warm days")
            XCUIDevice.shared.press(.home)
            wait(until: "the app is left") { app.state == .runningBackground }
            app.terminate()
            launch(.keptOnDisk)
            openSettings()
            openRow("list-tag")
            wait(until: "the name is kept") { value("warm days, 2 cheeses").exists }
        #endif
    }

    /// Everything Settings opens can be reached and read at the largest text size.
    @MainActor
    func testEveryPageOfSettingsOpensInTheLargestText() {
        launch(.firstLaunch, inLargestText: true)
        openSettings()
        keepScreenshot(named: "Settings in the largest text")
        for (row, title) in [
            ("list-milk", "Milk"), ("starter-cheeses", "Starter cheeses"),
            ("photo-credits", "Photo credits"), ("privacy-policy", "Privacy policy"),
        ] {
            openRow(row)
            expect(element("page-title"), toRead: title)
            keepScreenshot(named: "\(title) in the largest text")
            if row == "list-milk" {
                press(button("value"))
                wait(until: "the value is open") { element("value-use").exists }
                keepScreenshot(named: "A value in the largest text")
                goBackInSettings()
                expect(element("page-title"), toRead: title)
            }
            if row == "starter-cheeses" { XCTAssertFalse(button("restore-all").isEnabled) }
            goBackInSettings()
        }
    }
}

extension BookTestCase {
    @MainActor
    fileprivate func openSettings() {
        #if os(iOS)
            // The bar of a page has it on an iPad only.
            wait(until: "a page or Home is open") {
                button("home-button").exists || button("settings-button").exists
            }
            if !button("settings-button").exists { goHome() }
            press(button("settings-button"))
        #else
            app.typeKey(",", modifierFlags: .command)
        #endif
        wait(until: "Settings is open") { button("theme-plain").exists }
    }

    /// Settings itself is longer than the window.
    @MainActor
    fileprivate func openRow(_ identifier: String) {
        let row = button(identifier)
        wait(until: "there is a row \(identifier)") { row.exists }
        for _ in 0..<12 where !row.isHittable {
            #if os(macOS)
                settingsWindow.scroll(byDeltaX: 0, deltaY: -200)
            #else
                app.swipeUp()
            #endif
        }
        press(row)
    }

    /// The row of a value, by its name and how many cheeses use it.
    @MainActor
    fileprivate func value(_ words: String) -> XCUIElement {
        app.buttons.matching(identifier: "value")
            .matching(NSPredicate(format: "label == %@", words)).firstMatch
    }

    /// Types a name in place of the one there.
    @MainActor
    fileprivate func rename(to typed: String) {
        let field = element("value-name")
        wait(until: "the name is there") { field.exists }
        #if os(iOS)
            // In the last letters, from where the cursor goes to the end of the word.
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        #else
            field.click()
            app.typeKey(.rightArrow, modifierFlags: .command)
        #endif
        let count = (field.value as? String)?.count ?? 0
        let delete = XCUIKeyboardKey.delete.rawValue
        type(String(repeating: delete, count: count) + typed, into: field)
    }

    #if os(macOS)
        /// By the name SwiftUI gives it. The window of the book is open too.
        @MainActor
        private var settingsWindow: XCUIElement {
            app.windows["com_apple_SwiftUI_Settings_window"]
        }
    #endif

    @MainActor
    fileprivate func goBackInSettings() {
        #if os(iOS)
            goBack()
        #else
            press(settingsWindow.toolbars.buttons.firstMatch)
        #endif
    }

    /// Goes back to the page of the book.
    @MainActor
    fileprivate func closeSettings() {
        #if os(iOS)
            goBack()
            wait(until: "Settings is back") { button("theme-plain").exists }
            goBack()
            wait(until: "a page or Home is back") {
                button("continue-button").exists || button("next-page").exists
            }
            if button("continue-button").exists { press(button("continue-button")) }
        #else
            app.typeKey("w", modifierFlags: .command)
        #endif
    }
}
