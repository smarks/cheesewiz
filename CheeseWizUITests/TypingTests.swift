#if os(iOS)
    import XCTest

    /// Typing more than a screen has room for beside its keyboard.
    final class TypingTests: BookTestCase {
        /// From the foot of the description to the row below it.
        @MainActor private var gapBelow: CGFloat = 0
        @MainActor private var lineHeight: CGFloat = 0

        @MainActor
        func testTheLineBeingTypedStaysAboveTheKeyboard() {
            openDescriptionOfANewCheese()
            typeTenLinesInSight()
        }

        @MainActor
        func testTheLineBeingTypedStaysAboveTheKeyboardInTheLargestText() {
            openDescriptionOfANewCheese(inLargestText: true)
            typeTenLinesInSight()
        }

        /// Between the row of buttons and the keyboard there is room for a line, no more.
        @MainActor
        func testTheLineBeingTypedStaysInSightWithThePhoneOnItsSide() {
            openDescriptionOfANewCheese(inLargestText: true)
            XCUIDevice.shared.orientation = .landscapeLeft
            wait(until: "the page is on its side") { app.frame.width > app.frame.height }
            typeTenLinesInSight()
        }

        /// The text's last line is behind the keyboard, and nobody asked to see it.
        @MainActor
        func testTypingInTheMiddleOfALongTextLeavesThePageWhereItIs() {
            openDescriptionOfANewCheese(inLargestText: true)
            typeTenLinesInSight()
            // A small screen is not long enough to do it in one.
            for _ in 1...3 where isFootInSight { pullThePageDown() }
            XCTAssertFalse(isFootInSight)
            let field = descriptionField
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            app.typeText(" and")
            wait(until: "a line in the middle has the word") { hasLine(endingIn: " and") }
            let before = rowBelow.frame
            XCTAssertFalse(isFootInSight)
            app.typeText(" more")
            wait(until: "the line has both words") { hasLine(endingIn: " and more") }
            keepScreenshot(named: "Typing in the middle")
            XCTAssertEqual(rowBelow.frame, before)
        }

        // MARK: Where things are

        @MainActor private var rowBelow: XCUIElement { element("values-category") }

        /// The frame of a field is cut off where it goes behind the keyboard. That of the
        /// row below it is not, and says where the field's foot really is.
        @MainActor private var isFootInSight: Bool {
            abs(rowBelow.frame.minY - gapBelow - descriptionField.frame.maxY) < 1
        }

        /// Clear of the buttons above, too.
        @MainActor private var isLastLineInSight: Bool {
            let top = descriptionField.frame.maxY - lineHeight
            return isFootInSight && top >= button("contents-button").frame.maxY
        }

        /// A line that is not the last.
        @MainActor
        private func hasLine(endingIn words: String) -> Bool {
            (descriptionField.value as? String)?.contains("\(words)\n") == true
        }

        /// As much of it as is on the screen. A keyboard that is folded away exists too.
        @MainActor private var heightOfKeyboard: CGFloat {
            let keyboard = app.keyboards.firstMatch
            guard keyboard.exists else { return 0 }
            return keyboard.frame.intersection(app.frame).height
        }

        // MARK: Typing

        @MainActor
        private func openDescriptionOfANewCheese(inLargestText: Bool = false) {
            launch(.empty, inLargestText: inLargestText, animates: true)
            press(button("first-cheese-button"))
            type("Gouda\n", into: nameField)
            waitUntilTypingEnds(in: nameField)
            scrollIntoReach(rowBelow)
            edit(descriptionField)
            type("", into: descriptionField)
            XCTAssertTrue(
                comesTrue { heightOfKeyboard > 100 },
                "no keyboard on the screen: has this simulator seen a hardware keyboard?"
            )
            // Now that it is a field, and all of it above the keyboard.
            scrollIntoReach(rowBelow)
            gapBelow = rowBelow.frame.minY - descriptionField.frame.maxY
            // An empty description has room for two.
            lineHeight = descriptionField.frame.height / 2
        }

        /// The cursor is on the last line, and that is at the foot of the field.
        @MainActor
        private func typeTenLinesInSight() {
            for line in 1...10 {
                type(line == 1 ? "Line 1" : "\nLine \(line)", into: descriptionField)
                // The field is never lower than two lines, so the first is not at its foot.
                guard line > 1 else { continue }
                wait(until: "line \(line) is above the keyboard") { isLastLineInSight }
            }
            keepScreenshot(named: "Ten lines")
        }

        /// Slowly, so that the page does not run on.
        @MainActor
        private func pullThePageDown() {
            let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            top.press(forDuration: 0.1, thenDragTo: lower, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
    }
#endif
