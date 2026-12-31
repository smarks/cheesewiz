import XCTest

final class HomeUITests: BookTestCase {
    @MainActor
    func testTheCheesesNotRatedAreAllInContentsAndHomeIsReachedFromThere() {
        launch(.cheeses, opensAtPage: false)
        scrollIntoReach(button("all-not-rated"))
        press(button("all-not-rated"))
        expect(element("page-title"), toRead: "Contents")
        XCTAssertEqual(
            app.buttons.matching(identifier: "contents-entry").allElementsBoundByIndex.last?.label,
            "Roquefort"
        )
        press(button("home-button"))
        expect(element("home-counts"), toRead: "4 cheeses · 3 rated · 3 tasted · 2 made")
    }

    #if os(iOS)
        /// The bar has one button more than it had, and what has no room in it iOS puts in a
        /// menu, or leaves out.
        @MainActor
        func testEveryButtonOfTheBarsCanBePressedInTheLargestText() {
            for isLargest in [false, true] {
                launch(.cheeses, inLargestText: isLargest, opensAtPage: false)
                expectInTheBar("contents-button", "new-cheese-button", "settings-button")
                keepScreenshot(named: "Home, largest text: \(isLargest)")
                scrollIntoReach(button("rated-cheese"))
                press(button("rated-cheese"))
                expect(nameField, toRead: "Brie de Meaux")
                press(button("next-page"))
                // The longest name, which the bar of Contents has in it.
                press(button("next-page"))
                expect(nameField, toRead: "Mozzarella di Bufala Campana")
                expectInTheBar(
                    "home-button", "contents-button", "new-cheese-button", "settings-button"
                )
                keepScreenshot(named: "Page, largest text: \(isLargest)")
                press(nameField)
                expectInTheBar(
                    "home-button", "contents-button", "new-cheese-button", "editing-done"
                )
                keepScreenshot(named: "Typing, largest text: \(isLargest)")
                endTyping()
                waitUntilTypingEnds(in: nameField)
                expectInTheBar("settings-button")
                press(button("contents-button"))
                expect(element("page-title"), toRead: "Contents")
                expectInTheBar("home-button", "back-to-page", "new-cheese-button")
                keepScreenshot(named: "Contents, largest text: \(isLargest)")
            }
        }

        @MainActor
        private func expectInTheBar(_ identifiers: String...) {
            for identifier in identifiers {
                wait(until: "\(identifier) can be pressed") {
                    button(identifier).exists && button(identifier).isHittable
                }
            }
        }
    #endif
}
