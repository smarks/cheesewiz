import XCTest

/// The front of the book. These also run on the iPad.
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

    @MainActor
    func testACheeseIsFoundFromHomeAndTurnedTo() {
        launch(.cheeses, opensAtPage: false)
        search(for: "comte")
        expect(button("search-result"), toRead: "Comté")
        keepScreenshot(named: "Search on Home")
        press(button("search-result"))
        expect(nameField, toRead: "Comté")
        press(button("home-button"))
        expect(element("page-title"), toRead: "CheeseWiz")
        XCTAssertFalse(button("search-result").exists)
    }

    #if os(iOS)
        /// With animations: iOS 26 lays out what moves away from the main thread, and a list
        /// that is made meanwhile ends the app.
        @MainActor
        func testHomeIsArrangedAnewEachTimeTheDeviceIsTurned() {
            launch(.rated, animates: true, opensAtPage: false)
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            let ratings = app.buttons.matching(identifier: "rated-cheese")
            let latest = app.staticTexts.matching(identifier: "home-part").element(boundBy: 1)
            /// Those of the ratings, and one more where the latest tastings are beside them.
            func columnCount() -> Int {
                let entries = ratings.allElementsBoundByIndex.map(\.frame)
                let edge = entries.map(\.maxX).max() ?? .infinity
                return Set(entries.map { $0.minX.rounded() }).count
                    + (latest.frame.minX >= edge ? 1 : 0)
            }
            wait(until: "Home is there") { ratings.firstMatch.exists && latest.exists }
            for _ in 1...2 {
                for (orientation, count) in [
                    (UIDeviceOrientation.portrait, isPad ? 2 : 1),
                    (.landscapeLeft, isPad ? 3 : 2),
                ] {
                    turn(to: orientation, watching: [ratings.firstMatch, latest])
                    wait(until: "there are \(count) columns") { columnCount() == count }
                    keepScreenshot(named: "Home in \(count) columns")
                }
            }
            expect(latest, toRead: "Latest tastings")
        }

        /// The bar has one button more than it had, and what has no room in it iOS puts in a
        /// menu, or leaves out.
        @MainActor
        func testEveryButtonOfTheBarsCanBePressedInTheLargestText() {
            // An iPad has the box in its bar, and no button that opens one.
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            let search = isPad ? "search-field" : "search-button"
            for isLargest in [false, true] {
                launch(.cheeses, inLargestText: isLargest, opensAtPage: false)
                expectInTheBar(
                    "contents-button", search, "new-cheese-button", "settings-button"
                )
                keepScreenshot(named: "Home, largest text: \(isLargest)")
                scrollIntoReach(button("rated-cheese"))
                press(button("rated-cheese"))
                expect(nameField, toRead: "Brie de Meaux")
                press(button("next-page"))
                // The longest name, which the bar of Contents has in it.
                press(button("next-page"))
                expect(nameField, toRead: "Mozzarella di Bufala Campana")
                expectInTheBar(
                    "home-button", "back-button", "contents-button", search,
                    "new-cheese-button"
                )
                // An iPhone's bar has no room for it, and Home has it.
                XCTAssertEqual(button("settings-button").exists, isPad)
                keepScreenshot(named: "Page, largest text: \(isLargest)")
                press(nameField)
                expectInTheBar(
                    "home-button", "back-button", "contents-button", search,
                    "new-cheese-button", "editing-done"
                )
                keepScreenshot(named: "Typing, largest text: \(isLargest)")
                endTyping()
                waitUntilTypingEnds(in: nameField)
                if isPad { expectInTheBar("settings-button") }
                press(button("contents-button"))
                expect(element("page-title"), toRead: "Contents")
                expectInTheBar("home-button", "back-button", "new-cheese-button")
                keepScreenshot(named: "Contents, largest text: \(isLargest)")
            }
        }

        @MainActor
        private func expectInTheBar(_ identifiers: String...) {
            for identifier in identifiers {
                wait(until: "\(identifier) can be pressed") {
                    element(identifier).exists && element(identifier).isHittable
                }
            }
        }
    #endif
}
