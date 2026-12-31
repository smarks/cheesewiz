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

    // MARK: Stars

    @MainActor
    func testACheeseRatedOnHomeStaysThereWithItsNotesUntilHomeIsOpenedAnew() {
        launch(.firstLaunch, opensAtPage: false)
        let (gouda, stars) = (rating(named: "Rating of Gouda"), "Rating of Gouda")
        scrollIntoReach(gouda)
        keepScreenshot(named: "Home with nothing rated")
        let place = gouda.frame
        rate(4, named: stars)
        expect(gouda, toRead: "4 out of 5")
        expect(element("home-counts"), toRead: "40 cheeses · 1 rated · 1 tasted · 0 made")
        rate(2, named: stars)
        expect(gouda, toRead: "2 out of 5")
        XCTAssertEqual(gouda.frame, place)
        keepScreenshot(named: "Home with first stars")

        expect(button("add-notes"), toRead: "Add notes on Gouda")
        press(button("add-notes"))
        expect(element("page-title"), toRead: "Tastings · Gouda")
        type("Like caramel.", into: element("tasting-notes"))
        endTyping()
        expect(element("tasting-notes"), toRead: "Like caramel.")
        expect(element("rating"), toRead: "2 out of 5")
        XCTAssertEqual(app.buttons.matching(identifier: "delete-entry").count, 1)
        goBack()
        expect(gouda, toRead: "2 out of 5")
        XCTAssertEqual(gouda.frame, place)
        // The star that is the rating takes it away, and the tasting stays.
        rate(2, named: stars)
        expect(gouda, toRead: "Not rated")
        XCTAssertTrue(button("add-notes").exists)
        rate(5, named: stars)
        expect(gouda, toRead: "5 out of 5")

        press(button("contents-button"))
        press(button("home-button"))
        expect(button("rated-cheese"), toRead: "Gouda")
        expect(button("latest-tasting"), toRead: "Gouda")
        XCTAssertEqual(app.buttons.matching(identifier: "rated-cheese").count, 1)
        XCTAssertFalse(button("add-notes").exists)
    }

    @MainActor
    func testACheeseNotRatedYetGetsItsStarsWhereItStands() {
        launch(.rated, opensAtPage: false)
        let stars = "Rating of Brillat-Savarin"
        scrollIntoReach(rating(named: stars))
        let place = rating(named: stars).frame
        keepScreenshot(named: "Home with some rated")
        rate(3, named: stars)
        expect(rating(named: stars), toRead: "3 out of 5")
        expect(button("add-notes"), toRead: "Add notes on Brillat-Savarin")
        XCTAssertEqual(rating(named: stars).frame, place)
        expect(element("home-counts"), toRead: "40 cheeses · 17 rated · 18 tasted · 2 made")
        XCTAssertEqual(app.buttons.matching(identifier: "cheese-to-rate").count, 3)
        keepScreenshot(named: "Home with one more rated")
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

        @MainActor
        func testStarsAndNotesOnHomeAreInReachInTheLargestText() {
            launch(.firstLaunch, inLargestText: true, opensAtPage: false)
            let window = app.windows.firstMatch.frame
            for name in ["Cheddar", "Mozzarella di Bufala Campana"] {
                let stars = rating(named: "Rating of \(name)")
                scrollIntoReach(stars)
                keepScreenshot(named: "\(name), largest text")
                rate(5, named: "Rating of \(name)")
                expect(stars, toRead: "5 out of 5")
                XCTAssertGreaterThanOrEqual(stars.frame.width, 5 * 44)
                XCTAssertGreaterThanOrEqual(stars.frame.height, 44)
                let notes = app.buttons["Add notes on \(name)"].firstMatch
                scrollIntoReach(notes)
                for control in [stars.frame, notes.frame] {
                    XCTAssertGreaterThanOrEqual(control.minX, window.minX)
                    XCTAssertLessThanOrEqual(control.maxX, window.maxX)
                }
                keepScreenshot(named: "\(name) rated, largest text")
            }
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
