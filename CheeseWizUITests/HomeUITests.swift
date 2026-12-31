import XCTest

/// The front of the book, and the search in Contents. These also run on the iPad.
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

    // MARK: Contents

    @MainActor
    func testContentsIsNarrowedToASearchThatOutlastsAPageUntilItIsCleared() {
        launch(.cheeses)
        press(button("contents-button"))
        expect(element("contents-count"), toRead: "4 cheeses")
        lookInContents(for: "comte")
        expect(element("contents-count"), toRead: "1 of 4 cheeses matches “comte”")
        XCTAssertEqual(entries, ["Comté"])
        XCTAssertFalse(button("contents-recipe").exists)
        keepScreenshot(named: "Contents searched")

        press(button("contents-entry"))
        expect(nameField, toRead: "Comté")
        press(button("contents-button"))
        expect(element("contents-count"), toRead: "1 of 4 cheeses matches “comte”")
        expect(element("search-field"), toRead: "comte")
        XCTAssertEqual(entries, ["Comté"])

        press(button("clear-search"))
        expect(element("contents-count"), toRead: "4 cheeses")
        XCTAssertEqual(entries.count, 4)

        lookInContents(for: "gougeres")
        // The recipe itself, and the cheese it is linked to.
        expect(button("contents-recipe"), toRead: "Gougères")
        XCTAssertEqual(entries, ["Comté"])
    }

    @MainActor
    func testWhatIsNotFoundOrNotShownIsSaidWithTheWaysOutOfIt() {
        launch(.cheeses)
        press(button("contents-button"))
        lookInContents(for: "wensleydale")
        expect(element("contents-nothing"), toRead: "Nothing in the book matches “wensleydale”.")
        XCTAssertFalse(button("show-all-cheeses").exists)
        keepScreenshot(named: "Contents without a find")
        press(button("clear-search"))

        choose("Tasted", in: element("contents-show"))
        lookInContents(for: "roquefort")
        expect(
            element("contents-nothing"),
            toRead: "No tasted cheese matches “roquefort”. One cheese that is not tasted does."
        )
        keepScreenshot(named: "Contents with a find not shown")
        press(button("show-all-cheeses"))
        expect(element("contents-count"), toRead: "1 of 4 cheeses matches “roquefort”")
        XCTAssertEqual(entries, ["Roquefort"])
    }

    @MainActor private var entries: [String] {
        app.buttons.matching(identifier: "contents-entry").allElementsBoundByIndex.map(\.label)
    }

    @MainActor
    private func lookInContents(for words: String) {
        press(element("search-field"))
        type(words, into: element("search-field"))
    }

    #if os(iOS)
        /// On its side the device has room for one column more, and an iPhone for the whole bar
        /// in one line. With animations, for the reason given at the test of Home.
        @MainActor
        func testContentsIsArrangedAnewAndStaysSearchedWhenTheDeviceIsTurned() {
            launch(.rated, animates: true)
            press(button("contents-button"))
            lookInContents(for: "france")
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            let all = app.buttons.matching(identifier: "contents-entry")
            let (title, field) = (element("page-title"), element("search-field"))
            func columnCount() -> Int {
                Set(all.allElementsBoundByIndex.map { $0.frame.minX.rounded() }).count
            }
            for _ in 1...2 {
                for (orientation, count) in [
                    (UIDeviceOrientation.portrait, isPad ? 2 : 1),
                    (.landscapeLeft, isPad ? 3 : 2),
                ] {
                    turn(to: orientation, watching: [title, field])
                    let isInOneLine = isPad || orientation != .portrait
                    wait(until: "the bar is arranged") {
                        (field.frame.minX > title.frame.maxX) == isInOneLine
                    }
                    wait(until: "there are \(count) columns") { columnCount() == count }
                    expect(field, toRead: "france")
                    keepScreenshot(named: "Contents in \(count) columns")
                }
            }
        }

        /// The field alone stays, and the menus scroll with the list.
        @MainActor
        func testOnlyTheSearchFieldStaysInTheLargestText() {
            launch(.cheeses, inLargestText: true)
            press(button("contents-button"))
            let field = element("search-field")
            wait(until: "Contents is open") { field.exists }
            let place = field.frame
            for control in ["contents-group-by", "contents-show"] {
                scrollIntoReach(element(control))
            }
            scrollIntoReach(app.buttons["Atlas"].firstMatch)
            scrollIntoReach(button("deleted-button"))
            keepScreenshot(named: "Contents scrolled, largest text")
            XCTAssertEqual(field.frame, place)
            XCTAssertTrue(field.isHittable)
            XCTAssertFalse(element("contents-group-by").isHittable)
            lookInContents(for: "roquefort")
            expect(button("contents-entry"), toRead: "Roquefort")
            // On an iPhone it is brought up past the menus, or the keyboard would cover it.
            wait(until: "the whole count is in sight") {
                let count = element("contents-count").frame
                return count.minY > field.frame.maxY && count.maxY < footOfSight
            }
            keepScreenshot(named: "Contents searched, largest text")
        }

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
                // The tags have no check mark of their own, so the bar has it.
                scrollIntoReach(button("open-tag-field"))
                press(button("open-tag-field"))
                expectInTheBar(
                    "home-button", "back-button", "contents-button", search,
                    "new-cheese-button", "editing-done"
                )
                keepScreenshot(named: "Typing, largest text: \(isLargest)")
                endTyping()
                wait(until: "the plus is back") { button("open-tag-field").exists }
                XCTAssertFalse(checkMark.exists)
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
