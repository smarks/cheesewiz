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
        case recipes
        case regions
        case photos
        case rated
        /// Not a name the app knows, so that no book can be opened.
        case noSuchBook
    }

    /// How long a condition may take to come true. It is a limit, not a wait.
    var patience: TimeInterval = 60

    @MainActor let app = XCUIApplication()
    /// Whether anything has been pressed since the app was launched.
    @MainActor private var hasPressed = false

    override func setUp() {
        continueAfterFailure = false
    }

    /// The Mac has no text sizes, and ignores the request for the largest. Typing is saved
    /// whenever it pauses, unless a test has something else to see saving.
    ///
    /// Before each press XCTest waits until as many animations have ended as have begun. Of
    /// one that is cut short, such as the fade of a button that leaves the bar as it is
    /// pressed, iOS now and then tells the beginning twice and the end once. XCTest then
    /// waits a minute before every press, though the app is at rest. Without animations
    /// there is nothing to count, so a test has them only where it is about a movement: of
    /// the keyboard, of the page under what is typed, of a swipe or of the turned device.
    ///
    /// The app opens on Home. Most tests are about a page, and have it open on the page last
    /// read or, when none was, on page 1; a test about Home or the opening does not.
    @MainActor
    func launch(
        _ fixture: Fixture, inLargestText: Bool = false, savesAtPauses: Bool = true,
        animates: Bool = false, opensAtPage: Bool = true
    ) {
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
        // Each has a value. One without takes the next name for its value, and the Mac takes
        // the word that is then left over for a file to open: it shows no window.
        if opensAtPage { app.launchArguments += ["-opensAtPage", "YES"] }
        if !savesAtPauses { app.launchArguments += ["-endlessTypingPause", "YES"] }
        if !animates { app.launchArguments += ["-withoutAnimations", "YES"] }
        if inLargestText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        }
        app.launch()
        hasPressed = false
        #if os(macOS)
            // On a busy Mac it can start behind another app, and then has no window and
            // takes no cursor.
            app.activate()
            wait(until: "the app is in front with its window") {
                app.state == .runningForeground && app.windows.firstMatch.exists
            }
        #endif
    }

    // MARK: Parts of a page

    @MainActor var nameField: XCUIElement { element("cheese-name") }
    @MainActor var descriptionField: XCUIElement { element("cheese-description") }
    @MainActor var position: XCUIElement { element("page-position") }
    @MainActor var tagNames: [String] {
        app.buttons.matching(identifier: "tag").allElementsBoundByIndex.map(\.label)
    }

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
        let place = placeAtRest(of: element)
        #if os(macOS)
            if let spot = spot(on: element, at: place) { spot.click() } else { element.click() }
        #else
            if place != nil { element.tap() }
        #endif
    }

    @MainActor
    func doublePress(_ element: XCUIElement) {
        let place = placeAtRest(of: element)
        #if os(macOS)
            if let spot = spot(on: element, at: place) {
                spot.doubleClick()
            } else {
                element.doubleClick()
            }
        #else
            if place != nil { element.doubleTap() }
        #endif
    }

    /// Waits until the element stands still. A page that has just opened still moves its rows
    /// as its pictures and its map come, and a press would land on another. Nil if there is
    /// none.
    ///
    /// On GitHub's Macs the rows of the first page were seen to stand still for a second or
    /// more, and to move then.
    @MainActor
    private func placeAtRest(of element: XCUIElement) -> CGRect? {
        #if os(macOS)
            let rest: TimeInterval = hasPressed ? 0 : 2
        #else
            let rest: TimeInterval = 0
        #endif
        hasPressed = true
        var place: CGRect?
        var arrival = Date()
        let isAtRest = comesTrue {
            let last = place
            place = try? element.snapshot().frame
            guard place != nil, place == last else {
                arrival = Date()
                return false
            }
            return Date().timeIntervalSince(arrival) >= rest
        }
        if !isAtRest {
            logWhatIsThere()
            keepScreenshot(named: "Nothing to press")
            XCTFail("\(element) is not there, or does not stand still")
        }
        return place
    }

    #if os(macOS)
        /// Where to click an element that does not count as hittable, though the mouse reaches
        /// it: an AppKit view lies over it, as over the pictures for what is dropped on them.
        /// Nil for one that does count, or that is out of the window or under one of its bars.
        @MainActor
        private func spot(on element: XCUIElement, at place: CGRect?) -> XCUICoordinate? {
            let window = app.windows["book"].firstMatch.frame
            guard let place, !element.isHittable, window.contains(CGPoint(x: place.midX, y: place.midY)),
                (window.minY + 52...window.maxY - 35).contains(place.midY)
            else { return nil }
            return element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        }
    #endif

    /// Scrolls a screen up or down until all of this part of it is in sight: clear of the bar
    /// above, of the keyboard, and of the bar at the foot of a cheese's page. What lies under
    /// that bar counts as hittable, and a press on it would land on the bar.
    ///
    /// It moves by no more than it has to, where a swipe would throw it by most of a screen.
    @MainActor
    func scrollIntoReach(_ element: XCUIElement) {
        wait(until: "\(element) is there") { element.exists }
        let window = app.windows.firstMatch
        for _ in 0..<20 {
            let (frame, top) = (element.frame, window.frame.minY + 100)
            let foot = footOfSight
            let distance =
                if frame.maxY > foot { frame.maxY - foot + 20 } else if frame.minY < top {
                    frame.minY - top - 20
                } else { CGFloat(0) }
            guard distance != 0 else {
                XCTAssertTrue(element.isHittable, "\(element) is covered")
                return
            }
            let longest = window.frame.height / 3
            let step = max(-longest, min(distance, longest))
            #if os(macOS)
                window.scroll(byDeltaX: 0, deltaY: -step)
                // The page goes on for a moment after the wheel.
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
            #else
                // In the page's margin, where a finger presses nothing.
                let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
                start.press(
                    forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -step)),
                    withVelocity: .slow, thenHoldForDuration: 0.2
                )
            #endif
        }
        keepScreenshot(named: "Out of reach")
        XCTFail("\(element) was not reached")
    }

    /// Where what can be pressed ends: at the bar at the foot, if the screen has one, or at
    /// the keyboard over it.
    @MainActor var footOfSight: CGFloat {
        var foot = app.windows.firstMatch.frame.maxY
        let bar = button("previous-page")
        if bar.exists { foot = min(foot, bar.frame.minY) }
        #if os(iOS)
            let keyboard = app.keyboards.firstMatch
            // The words it suggests stand above its own frame.
            if keyboard.exists { foot = min(foot, keyboard.frame.minY - 60) }
        #endif
        return foot
    }

    @MainActor
    func choose(_ option: String, in menu: XCUIElement) {
        press(menu)
        press(itemOfOpenMenu(option))
    }

    @MainActor
    func itemOfOpenMenu(_ title: String) -> XCUIElement {
        #if os(macOS)
            app.menuItems[title].firstMatch
        #else
            app.buttons[title].firstMatch
        #endif
    }

    @MainActor
    func goBack() { press(button("back-button")) }

    #if os(iOS)
        @MainActor
        func leaveAndEndTheApp() {
            XCUIDevice.shared.press(.home)
            wait(until: "the app is left") { app.state == .runningBackground }
            app.terminate()
        }
    #endif

    /// Types once the field has the cursor, and fails if it does not get it.
    @MainActor
    func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(comesTrue { hasCursor(field) }, "\(field) did not take the cursor")
        app.typeText(text)
    }

    @MainActor
    func waitUntilTypingEnds(in field: XCUIElement) {
        XCTAssertTrue(
            comesTrue { field.exists && !hasCursor(field) },
            "\(field) kept the cursor or is gone")
    }

    /// Whether what has the cursor is the field or lies in it. iOS 26 also finds the prompt of
    /// an empty field by the field's identifier, and that never has the cursor. On the Mac
    /// the identifier finds the field alone, and more than the field can say it has it.
    @MainActor
    private func hasCursor(_ field: XCUIElement) -> Bool {
        #if os(macOS)
            if NSPredicate(format: "hasKeyboardFocus == true").evaluate(with: field) { return true }
            // Of several entries with a field of this name another can be the first found.
            // The cursor is meant for the one that is highest on the page.
            guard let found = try? field.snapshot(), !found.identifier.isEmpty else { return false }
            let focused = app.descendants(matching: .any).matching(
                NSPredicate(
                    format: "identifier == %@ AND hasKeyboardFocus == true", found.identifier)
            ).firstMatch
            guard let cursor = try? focused.snapshot() else { return false }
            return cursor.frame.minY <= found.frame.minY
        #else
            return isWhereTheCursorIs(field)
        #endif
    }

    @MainActor
    private func isWhereTheCursorIs(_ field: XCUIElement) -> Bool {
        let focused = app.descendants(matching: .any)
            .matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        // Each read in one look: between two, the cursor can leave, and a question to what is
        // no longer there ends the test.
        guard let cursor = try? focused.snapshot(), let place = try? field.snapshot() else {
            return false
        }
        if !place.identifier.isEmpty, cursor.identifier == place.identifier { return true }
        return place.frame.contains(CGPoint(x: cursor.frame.midX, y: cursor.frame.midY))
    }

    /// Opens a saved text for typing: at rest it is words, which take no cursor.
    @MainActor
    func edit(_ field: XCUIElement) {
        wait(until: "\(field) is there") { field.exists }
        press(button("edit-\(field.identifier)"))
    }

    /// What ends the typing: the check mark in the bar when there is one, which on iOS is found
    /// before the page, or else the one beside the field. One question for both: as a field
    /// opens the page is scrolled to it, and the check mark can go from the bar to the field.
    @MainActor var checkMark: XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "identifier == 'editing-done' OR identifier BEGINSWITH 'finish-'")
        ).firstMatch
    }

    /// On iOS the keyboard covers the arrows until it is put away.
    @MainActor
    func endTyping() {
        #if os(iOS)
            press(checkMark)
        #endif
    }

    /// iOS gives a text's words as its label, the Mac as its value.
    @MainActor
    func words(of text: XCUIElement) -> String {
        [text.label, text.value as? String ?? ""].joined()
    }

    /// Both give the words of a field as its value.
    @MainActor
    func expect(_ element: XCUIElement, toRead text: String) {
        let reads = comesTrue {
            element.exists && (element.value as? String == text || element.label == text)
        }
        if reads { return }
        logWhatIsThere()
        keepScreenshot(named: "Found instead")
        let found = element.exists ? "\(element.label) / \(element.value ?? "")" : "nothing"
        XCTFail("expected “\(text)”, found \(found)")
    }

    /// For what the layout has to come to while a keyboard leaves or the device turns.
    @MainActor
    func wait(until description: String, _ condition: () -> Bool) {
        let isTrue = comesTrue(condition)
        if !isTrue { logWhatIsThere() }
        XCTAssertTrue(isTrue, "never came true: \(description)")
    }

    /// Writes what is on the screen into the log, which `tools/gate.sh` lets through: of a run
    /// on GitHub the log is what there is to read without a download.
    @MainActor
    private func logWhatIsThere() {
        guard let screen = try? app.snapshot() else {
            print("On screen: nothing can be read")
            return
        }
        var parts: [any XCUIElementSnapshot] = [screen]
        while let part = parts.popLast() {
            parts += part.children.reversed()
            guard !part.identifier.isEmpty, !part.identifier.hasPrefix("_") else { continue }
            let words = [part.label, part.value as? String ?? ""].joined(separator: " / ")
            print("On screen: \(part.identifier), \(words.prefix(60)), \(part.frame)")
        }
    }

    /// Looks until the condition holds. On a loaded machine one look can take longer than
    /// the limit, so only a look that began after the limit is the last.
    @MainActor
    func comesTrue(_ condition: () -> Bool) -> Bool {
        let limit = Date(timeIntervalSinceNow: patience)
        while true {
            let isLastLook = Date() >= limit
            if condition() { return true }
            if isLastLook { return false }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }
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
