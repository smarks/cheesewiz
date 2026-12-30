import XCTest

/// Opens the app on one of its fixture books, and finds and works the parts of a page the
/// same way on iOS and on the Mac.
class BookTestCase: XCTestCase {
    /// The books of `FixtureBook` in the app.
    enum Fixture: String {
        case cheeses
        case empty
        case firstLaunch
        case unfilled
        case fullDisk
        case newOnDisk
        case keptOnDisk
        /// Not a name the app knows, so that no book can be opened.
        case noSuchBook
    }

    /// How long a condition may take to come true. It is a limit, not a wait.
    let patience: TimeInterval = 30

    @MainActor let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    /// The Mac has no text sizes, and ignores the request.
    @MainActor
    func launch(_ fixture: Fixture, inLargestText: Bool = false) {
        #if os(iOS)
            // A test that turned the device and then failed leaves it turned, even for the
            // next run.
            XCUIDevice.shared.orientation = .portrait
        #endif
        app.launchArguments = [
            "-fixtureBook", fixture.rawValue,
            // Without this the Mac may reopen the windows of an earlier run.
            "-ApplePersistenceIgnoreState", "YES",
        ]
        if inLargestText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        }
        app.launch()
    }

    // MARK: Parts of a page

    @MainActor var nameField: XCUIElement { element("cheese-name") }
    @MainActor var descriptionField: XCUIElement { element("cheese-description") }
    @MainActor var position: XCUIElement { element("page-position") }

    @MainActor
    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @MainActor
    func button(_ identifier: String) -> XCUIElement {
        app.buttons[identifier].firstMatch
    }

    // MARK: Working them

    @MainActor
    func press(_ element: XCUIElement) {
        if !element.waitForExistence(timeout: patience) {
            keepScreenshot(named: "Nothing to press")
            XCTFail("\(element) is not there")
        }
        #if os(macOS)
            element.click()
        #else
            element.tap()
        #endif
    }

    /// Scrolls the page until this part of it is above the bar at the foot. A press on
    /// something still under the bar would land on the bar.
    @MainActor
    func scrollClearOfBar(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: patience), "\(element) is not there")
        let bar = button("previous-page")
        for _ in 0..<5 where element.frame.maxY > bar.frame.minY {
            #if os(macOS)
                app.windows.firstMatch.scroll(byDeltaX: 0, deltaY: -200)
            #else
                app.swipeUp()
            #endif
        }
        XCTAssertLessThanOrEqual(element.frame.maxY, bar.frame.minY, "the page did not scroll")
    }

    @MainActor
    func doublePress(_ element: XCUIElement) {
        #if os(macOS)
            element.doubleClick()
        #else
            element.doubleTap()
        #endif
    }

    /// Types once the field has the cursor, and fails if it does not get it.
    @MainActor
    func type(_ text: String, into field: XCUIElement) {
        wait(for: "hasKeyboardFocus == true", on: field, "\(field) did not take the cursor")
        app.typeText(text)
    }

    @MainActor
    func waitUntilTypingEnds(in field: XCUIElement) {
        wait(for: "hasKeyboardFocus == false", on: field, "\(field) kept the cursor")
    }

    /// On iOS the keyboard covers the arrows until it is put away.
    @MainActor
    func endTyping() {
        #if os(iOS)
            press(button("editing-done"))
        #endif
    }

    /// iOS gives a text's words as its label, the Mac as its value, and both give those of
    /// a field as its value.
    @MainActor
    func expect(_ element: XCUIElement, toRead text: String) {
        let format = "exists == true AND (value == %@ OR label == %@)"
        let predicate = NSPredicate(format: format, text, text)
        let reads = XCTNSPredicateExpectation(predicate: predicate, object: element)
        guard XCTWaiter.wait(for: [reads], timeout: patience) != .completed else { return }
        keepScreenshot(named: "Found instead")
        let found = element.exists ? "\(element.label) / \(element.value ?? "")" : "nothing"
        XCTFail("expected “\(text)”, found \(found)")
    }

    /// For what the layout has to come to while a keyboard leaves or the device turns.
    @MainActor
    func wait(until description: String, _ condition: () -> Bool) {
        let limit = Date(timeIntervalSinceNow: patience)
        while !condition() {
            guard Date() < limit else { return XCTFail("never came true: \(description)") }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }
    }

    @MainActor
    private func wait(for condition: String, on element: XCUIElement, _ failure: String) {
        let comesTrue = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: condition),
            object: element
        )
        XCTAssertEqual(XCTWaiter.wait(for: [comesTrue], timeout: patience), .completed, failure)
    }

    @MainActor
    func keepScreenshot(named name: String) {
        #if os(iOS)
            // The app's own screenshot is cut off when the device is on its side.
            let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        #else
            let screenshot = XCTAttachment(screenshot: app.screenshot())
        #endif
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
