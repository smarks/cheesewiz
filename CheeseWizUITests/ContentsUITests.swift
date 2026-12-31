import XCTest

final class ContentsUITests: BookTestCase {
    @MainActor
    func testContentsIsRegroupedAndFilteredAndTurnsToAPage() throws {
        launch(.cheeses)
        press(button("contents-button"))
        try expectEntries(["Brie de Meaux", "Comté", "Mozzarella di Bufala Campana", "Roquefort"])

        // The list was read to its foot, and the menus are still in sight.
        choose("Milk", in: element("contents-group-by"))
        try expectEntries(["Mozzarella di Bufala Campana", "Brie de Meaux", "Comté", "Roquefort"])
        expectMenu("contents-group-by", toRead: "Group by: Milk")
        keepScreenshot(named: "Contents by milk")

        choose("Made", in: element("contents-show"))
        try expectEntries(["Mozzarella di Bufala Campana", "Comté"])
        expectMenu("contents-show", toRead: "Show: Made")
        expect(element("contents-count"), toRead: "Showing 2 of 4")

        pressEntry("Mozzarella di Bufala Campana")
        expect(nameField, toRead: "Mozzarella di Bufala Campana")
        expect(position, toRead: "page 3 of 4")

        press(button("contents-button"))
        try expectEntries(["Mozzarella di Bufala Campana", "Comté"])
        expectMenu("contents-group-by", toRead: "Group by: Milk")
        choose("Not yet tried", in: element("contents-show"))
        try expectEntries(["Roquefort"])
    }

    @MainActor
    func testContentsGroupedByRatingHasTheBestFirstWithTheirStars() throws {
        launch(.cheeses)
        press(button("contents-button"))
        choose("Rating", in: element("contents-group-by"))
        try expectEntries(["Brie de Meaux", "Mozzarella di Bufala Campana", "Comté", "Roquefort"])

        find(element("contents-heading"))
        expect(element("contents-heading"), toRead: "5 stars")
        for (name, rating) in [
            ("Brie de Meaux", "Rated 5 out of 5"),
            ("Mozzarella di Bufala Campana", "Rated 4.5 out of 5"), ("Comté", "Rated 4 out of 5"),
            ("Roquefort", "not tasted"),
        ] {
            let entry = app.buttons[name].firstMatch
            find(entry)
            let facts = try XCTUnwrap(entry.value as? String)
            XCTAssertTrue(facts.contains(rating), "\(name) says “\(facts)”")
        }
        keepScreenshot(named: "Contents by rating")
    }

    /// The starter cheeses' regions have their places on the map.
    @MainActor
    func testACheeseChosenInTheAtlasOpensItsPage() {
        launch(.firstLaunch)
        press(button("contents-button"))
        press(app.buttons["Atlas"].firstMatch)
        press(app.buttons["Asturias, Spain"].firstMatch)
        wait(until: "the region's cheeses are listed") {
            app.buttons["Cabrales"].firstMatch.exists
        }
        keepScreenshot(named: "Atlas")
        press(app.buttons["Cabrales"].firstMatch)
        expect(nameField, toRead: "Cabrales")
        press(button("contents-button"))
        XCTAssertTrue(app.buttons["Atlas"].firstMatch.isSelected)
    }

    @MainActor
    func testADeletedCheeseIsRestoredAndThenDestroyed() throws {
        launch(.cheeses)
        press(button("contents-button"))
        find(button("deleted-button"))
        XCTAssertFalse(button("deleted-button").isEnabled)
        pressEntry("Brie de Meaux")
        deleteThePage(named: "Brie de Meaux")
        expect(nameField, toRead: "Comté")

        openDeleted()
        expect(element("deleted-page"), toRead: "Brie de Meaux")
        keepScreenshot(named: "Deleted")
        press(button("restore"))
        expect(element("deleted-none"), toRead: "Nothing is in Deleted.")
        XCTAssertFalse(button("destroy-all").exists)
        goBack()
        try expectEntries(["Brie de Meaux", "Comté", "Mozzarella di Bufala Campana", "Roquefort"])
        pressEntry("Brie de Meaux")
        expect(position, toRead: "page 1 of 4 · first page")

        deleteThePage(named: "Brie de Meaux")
        openDeleted()
        press(button("destroy"))
        let question = "Delete “Brie de Meaux” permanently?"
        expect(element(question), toRead: question)
        keepScreenshot(named: "Deleted asks")
        press(app.buttons["Cancel"].firstMatch)
        expect(element("deleted-page"), toRead: "Brie de Meaux")
        press(button("destroy-all"))
        press(app.buttons["Delete permanently"].firstMatch)
        expect(element("deleted-none"), toRead: "Nothing is in Deleted.")
        goBack()
        try expectEntries(["Comté", "Mozzarella di Bufala Campana", "Roquefort"])
    }

    // MARK: Steps

    /// The words of a menu's button are its label on iOS and its title on the Mac.
    @MainActor
    private func expectMenu(_ identifier: String, toRead text: String) {
        let menu = element(identifier)
        wait(until: "\(identifier) reads “\(text)”") {
            menu.exists && (menu.label == text || menu.title == text)
        }
    }

    @MainActor
    private func deleteThePage(named name: String) {
        expect(nameField, toRead: name)
        scrollIntoReach(button("delete-cheese"))
        press(button("delete-cheese"))
        press(app.buttons["Move to Deleted"].firstMatch)
    }

    @MainActor
    private func openDeleted() {
        press(button("contents-button"))
        find(button("deleted-button"))
        press(button("deleted-button"))
        expect(element("page-title"), toRead: "Deleted")
    }

    @MainActor
    private func pressEntry(_ name: String) {
        find(app.buttons[name].firstMatch)
        press(app.buttons[name].firstMatch)
    }

    // MARK: Contents from its top to its foot

    /// Contents makes its entries as they come into sight, and in large text few are in
    /// sight at a time. So the list is read from its top to its foot, and read again while
    /// it is still changing.
    @MainActor
    private func expectEntries(_ names: [String]) throws {
        var listed = try entries()
        let limit = Date(timeIntervalSinceNow: patience)
        while listed != names, Date() < limit { listed = try entries() }
        XCTAssertEqual(listed, names)
    }

    @MainActor
    private func entries() throws -> [String] {
        func labels(in element: any XCUIElementSnapshot) -> [String] {
            element.identifier == "contents-entry"
                ? [element.label] : element.children.flatMap(labels)
        }
        var listed: [String] = []
        try goThroughContents {
            for label in try labels(in: app.snapshot()) where !listed.contains(label) {
                listed.append(label)
            }
            return false
        }
        return listed
    }

    @MainActor
    private func find(_ element: XCUIElement) {
        goThroughContents { isInSight(element) }
        XCTAssertTrue(isInSight(element), "\(element) is not in Contents")
    }

    /// Goes from the top of Contents down to its foot, or until what is looked for is there.
    @MainActor
    private func goThroughContents(until isFound: () throws -> Bool) rethrows {
        let foot = button("deleted-button")
        wait(until: "Contents is open") { foot.exists }
        for _ in 0..<40 where !isInSight(element("contents-count")) { scroll(by: -0.4) }
        for _ in 0..<40 {
            if try isFound() || isInSight(foot) { return }
            scroll(by: 0.4)
        }
        XCTFail("the foot of Contents never came into sight")
    }

    /// What has gone under the bar of Contents is in the window and cannot be pressed.
    @MainActor
    private func isInSight(_ element: XCUIElement) -> Bool {
        element.exists && app.windows.firstMatch.frame.contains(element.frame) && element.isHittable
    }

    /// Scrolls down by part of the window's height, or up for a negative part, and leaves
    /// the page at rest.
    @MainActor
    private func scroll(by part: CGFloat) {
        let window = app.windows.firstMatch
        #if os(macOS)
            window.scroll(byDeltaX: 0, deltaY: -part * window.frame.height)
        #else
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5 + part / 2))
            let to = window.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5 - part / 2))
            from.press(
                forDuration: 0.05, thenDragTo: to, withVelocity: .default,
                thenHoldForDuration: 0.1)
        #endif
    }
}
