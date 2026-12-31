import XCTest

final class PickerAndTagsTests: BookTestCase {
    /// The app is ended without warning, and everything chosen is there when it opens again.
    @MainActor
    func testANewCheeseIsGivenValuesAndTagsAndKeepsThem() {
        // Without animations a Return in the name ends the app on iPadOS 27, inside UIKit.
        launch(.newOnDisk, animates: true)
        press(button("new-cheese-button"))
        type("Gouda\n", into: nameField)
        waitUntilTypingEnds(in: nameField)

        openPicker("milk")
        press(row("picker-value", reading: "Cow"))
        press(element("picker-search"))
        type("she", into: element("picker-search"))
        press(row("picker-value", reading: "Sheep"))
        // Return after that ends the typing, and does not add the letters.
        app.typeText("\n")
        press(button("picker-search-clear"))
        press(element("picker-search"))
        type("Yak", into: element("picker-search"))
        press(row("picker-add", reading: "Add “Yak” to Milk"))
        wait(until: "Yak is ticked") { row("picker-value", reading: "Yak").isSelected }
        keepScreenshot(named: "Picker")
        closePicker()
        expect(button("values-milk"), toRead: "Cow; Sheep; Yak")

        openPicker("region")
        press(element("picker-search"))
        type("Jur", into: element("picker-search"))
        keepScreenshot(named: "Places")
        press(row("picker-place", reading: "Jura, Switzerland"))
        wait(until: "the region is ticked") {
            row("picker-value", reading: "Jura, Switzerland").isSelected
        }
        closePicker()
        expect(button("values-region"), toRead: "Jura, Switzerland")

        openTagField()
        // In the book already, with a small letter.
        type("Favorite\n", into: tagField)
        // Typing on without a pause has a test of its own.
        wait(until: "the first tag is on the page") { tagNames == ["favorite"] }
        type("winter,", into: tagField)
        wait(until: "both tags are on the page") { tagNames == ["favorite", "winter"] }
        type(" gift", into: tagField)
        expect(tagField, toRead: " gift")
        #if os(iOS)
            wait(until: "all that is offered is above the keyboard") {
                button("add-new-tag").frame.maxY <= app.keyboards.firstMatch.frame.minY
            }
        #endif
        keepScreenshot(named: "Tags")
        press(row("suggested-tag", reading: "gift idea, existing tag"))
        wait(until: "the suggested tag is on the page") {
            tagNames == ["favorite", "gift idea", "winter"]
        }
        let cross = app.buttons["Remove the tag winter"].firstMatch
        #if os(iOS)
            XCTAssertGreaterThanOrEqual(cross.frame.width, 44)
            XCTAssertGreaterThanOrEqual(cross.frame.height, 44)
            // Above the chip as it is drawn, and still in reach of a finger.
            cross.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        #else
            press(cross)
        #endif
        wait(until: "the tag is off the page") { tagNames == ["favorite", "gift idea"] }

        // Left in the field when the page is.
        type("late", into: tagField)
        endTyping()
        press(button("next-page"))
        expect(nameField, toRead: "Mozzarella di Bufala Campana")

        app.terminate()
        launch(.keptOnDisk)
        press(button("previous-page"))
        expect(nameField, toRead: "Gouda")
        expect(button("values-milk"), toRead: "Cow; Sheep; Yak")
        expect(button("values-region"), toRead: "Jura, Switzerland")
        XCTAssertEqual(tagNames, ["favorite", "gift idea", "late"])
    }

    /// A large iPhone on its side has a page as wide as an iPad's, with the field elsewhere on
    /// it, and turning it puts the keyboard away.
    @MainActor
    func testHalfATagStaysInTheFieldUntilTheReaderGoesOn() {
        launch(.cheeses, animates: true)
        let before = tagNames
        openTagField()
        type("gi", into: tagField)
        #if os(iOS)
            let window = app.windows.firstMatch
            XCUIDevice.shared.orientation = .landscapeLeft
            wait(until: "the page is on its side") { window.frame.width > window.frame.height }
            expect(tagField, toRead: "gi")
            keepScreenshot(named: "Half a tag on the side")
            XCUIDevice.shared.orientation = .portrait
            wait(until: "the page is upright") { window.frame.width < window.frame.height }
            if app.keyboards.firstMatch.exists { endTyping() }
            wait(until: "the keyboard is away") { !app.keyboards.firstMatch.exists }
        #endif
        expect(tagField, toRead: "gi")
        XCTAssertEqual(tagNames, before)
        keepScreenshot(named: "Half a tag")

        #if os(iOS)
            app.swipeDown()
        #endif
        openPicker("milk")
        closePicker()
        wait(until: "the text is a tag") { tagNames == (before + ["gi"]).sorted() }
    }

    @MainActor
    func testARegionChosenInThePickerIsOnTheMapsAtOnce() {
        for isLargest in [false, true] {
            let size = isLargest ? " in the largest text" : ""
            launch(.cheeses, inLargestText: isLargest)
            expect(nameField, toRead: "Brie de Meaux")
            openPicker("region")
            press(element("picker-search"))
            type("Jur", into: element("picker-search"))
            press(row("picker-place", reading: "Jura, Switzerland"))
            wait(until: "the region is ticked") {
                row("picker-value", reading: "Jura, Switzerland").isSelected
            }
            closePicker()
            let map = element("region-map")
            wait(until: "it is on the map of the page") {
                map.exists && map.label.contains("Jura, Switzerland")
            }
            scrollIntoReach(map)
            keepScreenshot(named: "Chosen region on the page\(size)")

            press(button("contents-button"))
            press(app.buttons["Atlas"].firstMatch)
            press(app.buttons["Jura, Switzerland"].firstMatch)
            wait(until: "the cheese is listed in the Atlas") {
                app.buttons["Brie de Meaux"].firstMatch.exists
            }
            keepScreenshot(named: "Chosen region in the Atlas\(size)")
        }
    }

    #if os(iOS)
        /// Nobody waits for the cursor to come back after Return: letters that no field takes
        /// are lost, and keys that are not on the screen cannot be tapped.
        @MainActor
        func testTheKeyboardStaysWhileOneTagIsTypedAfterAnother() {
            launch(.cheeses, animates: true)
            XCTAssertEqual(tagNames, [])
            openTagField()
            wait(until: "the keyboard is up") { isKeyboardUp }
            let more = ["winter", "smoky", "alpha", "beta", "gamma", "delta"]
            let keys = keysOnScreen(for: "washednutty\n" + more.joined())
            // Shows the same whatever is typed. An iPad's keyboard has two of it.
            let stillKey = app.keyboards.keys["more"].firstMatch.frame
            for tag in ["washed", "nutty"] {
                for key in tag { keys[key]?.tap() }
                let before = grays(in: stillKey)
                keys["\n"]?.tap()
                // With a field of one line it goes, and is back within a second.
                let end = Date(timeIntervalSinceNow: 1.5)
                while Date() < end {
                    let change = zip(before, grays(in: stillKey)).map { abs($0 - $1) }.max()
                    XCTAssertLessThan(change ?? .max, 40, "the keyboard left after \(tag)")
                }
            }
            wait(until: "both are tags") {
                tagNames.map { $0.lowercased() } == ["nutty", "washed"]
            }
            // One right after another, on the keys, which is a letter every 400 milliseconds.
            // `typeText` has one every 20, and so soon after a Return some are lost or change
            // places, as the page is just taking the tag out of the field. No person types
            // that fast: on an iPad none was at 28 milliseconds, nor at 100.
            for key in more.joined(separator: "\n") + "\n" { keys[key]?.tap() }
            wait(until: "all are tags") {
                tagNames.map { $0.lowercased() }.sorted() == (more + ["nutty", "washed"]).sorted()
            }
            XCTAssertTrue(isKeyboardUp)
            keepScreenshot(named: "Tags one after another")

            let long = "for the board after dinner on the last evening of the year by the sea"
            type(long, into: tagField)
            wait(until: "a long one is in sight with what is offered for it") {
                app.navigationBars.firstMatch.frame.maxY <= tagField.frame.minY
                    && button("add-new-tag").frame.maxY <= keyboardTop
            }
            keepScreenshot(named: "A long tag")
            // On the keys of the screen, as a person does. `typeText` sends the Return of a
            // keyboard with a plug, and an iPad passes over one on the screen right after that.
            keys["\n"]?.tap()
            wait(until: "the long one is a tag") { tagNames.contains(long) }

            // Return in a field that is empty again.
            keys["\n"]?.tap()
            waitUntilTagFieldCloses()
            wait(until: "the keyboard is away") { !isKeyboardUp }
        }

        /// The places of these keys on the screen. They are places in the system's own screen,
        /// which is the same: after a tap on a place in the app, the test waits until nothing
        /// in the app moves, and would not see the keyboard go.
        @MainActor
        private func keysOnScreen(for letters: String) -> [Character: XCUICoordinate] {
            let screen = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            var keys: [Character: XCUICoordinate] = [:]
            for letter in Set(letters) {
                let label = letter == "\n" ? "return" : String(letter)
                let key = app.keyboards.firstMatch.descendants(matching: .any)
                    .matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
                XCTAssertTrue(key.exists, "no key for \(label)")
                keys[letter] = screen.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: key.frame.midX, dy: key.frame.midY))
            }
            return keys
        }

        /// How light the screen is now at each point of this part of it, from 0 to 255.
        @MainActor
        private func grays(in frame: CGRect) -> [Int] {
            let image = XCUIScreen.main.screenshot().image
            let (width, height) = (Int(frame.width), Int(frame.height))
            var grays = [UInt8](repeating: 0, count: width * height)
            grays.withUnsafeMutableBytes { bytes in
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue)
                guard let context, let screen = image.cgImage else {
                    return XCTFail("the picture of the screen cannot be read")
                }
                // Upside down, as the context counts from the foot.
                let foot = image.size.height - frame.maxY
                context.draw(
                    screen,
                    in: CGRect(origin: CGPoint(x: -frame.minX, y: -foot), size: image.size))
            }
            return grays.map(Int.init)
        }

        /// Return on a keyboard with keys, not the one on the screen.
        private var returnKey: XCUIKeyboardKey { XCUIKeyboardKey(rawValue: "\n") }

        /// The cursor stays where it is, for the arrows to go on and for the next tag.
        @MainActor
        func testReturnTakesTheRowTheArrowsHaveReached() {
            launch(.cheeses)
            openPicker("milk")
            press(element("picker-search"))
            wait(until: "the search has the cursor") { isKeyboardUp }
            pressDownArrow(toReach: "Buffalo")
            app.typeKey(returnKey, modifierFlags: [])
            wait(until: "Buffalo is ticked") { row("picker-value", reading: "Buffalo").isSelected }
            pressDownArrow(toReach: "Cow")
            app.typeKey(returnKey, modifierFlags: [])
            wait(until: "Cow is not ticked") { !row("picker-value", reading: "Cow").isSelected }
            closePicker()
            expect(button("values-milk"), toRead: "Buffalo")

            openTagField()
            type("gi", into: tagField)
            pressDownArrow(toReach: "gift idea, existing tag")
            app.typeKey(returnKey, modifierFlags: [])
            wait(until: "the suggestion is a tag") { tagNames == ["gift idea"] }
            type("fav", into: tagField)
            pressDownArrow(toReach: "favorite, existing tag")
            // Return on the screen's keyboard.
            app.typeText("\n")
            wait(until: "that one is a tag") { tagNames == ["favorite", "gift idea"] }
            type("late", into: tagField)
            app.typeKey(returnKey, modifierFlags: [])
            wait(until: "the text is a tag") { tagNames == ["favorite", "gift idea", "late"] }
            app.typeKey(returnKey, modifierFlags: [])
            waitUntilTagFieldCloses()
            XCTAssertEqual(tagNames, ["favorite", "gift idea", "late"])
        }

        @MainActor
        private func pressDownArrow(toReach words: String) {
            app.typeKey(.downArrow, modifierFlags: [])
            let chosen = app.buttons.matching(NSPredicate(format: "value == 'Return chooses this'"))
            wait(until: "Return is for \(words)") {
                chosen.count == 1 && chosen.firstMatch.label == words
            }
        }

        /// It comes over the page after the last letter, and nothing is typed after that.
        @MainActor
        func testWhatIsOfferedIsAboveAKeyboardThatComesBack() {
            launch(.cheeses, animates: true)
            openTagField()
            type("gi", into: tagField)
            for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
                let name = orientation.isPortrait ? "upright" : "on its side"
                turn(orientation)
                expectTheOfferInSight(name)
                endTyping()
                wait(until: "the keyboard is away") { !isKeyboardUp }
                press(tagField)
                expectTheOfferInSight("\(name), back in the field")
                keepScreenshot(named: "Offered \(name)")
            }
        }

        @MainActor
        private func expectTheOfferInSight(_ name: String) {
            wait(until: "the field and its first row are in sight \(name)") {
                isKeyboardUp
                    && app.navigationBars.firstMatch.frame.maxY <= tagField.frame.minY
                    && button("suggested-tag").frame.maxY <= keyboardTop
            }
        }

        @MainActor
        func testAPickerOnAPhoneOnItsSideKeepsItsTitleAndDone() {
            for isLargest in [false, true] {
                launch(.cheeses, inLargestText: isLargest, animates: true)
                openPicker("region")
                press(element("picker-search"))
                type("Jur", into: element("picker-search"))
                turn(.landscapeLeft)
                if !isKeyboardUp { press(element("picker-search")) }
                wait(until: "the head of the picker is above the keyboard") {
                    isKeyboardUp && element("picker-title").frame.minY >= 0
                        && button("picker-done").frame.minY >= 0
                        && element("picker-search").frame.maxY <= keyboardTop
                }
                keepScreenshot(named: "Picker on its side\(isLargest ? ", largest" : "")")
                closePicker()
            }
        }
    #endif

    @MainActor
    func testThePickerAndTheTagsCanBeWorkedInTheLargestText() {
        launch(.cheeses, inLargestText: true)
        press(button("next-page"))
        press(button("next-page"))
        expect(nameField, toRead: "Mozzarella di Bufala Campana")
        openPicker("texture")
        press(row("picker-value", reading: "Crumbly"))
        keepScreenshot(named: "Picker in the largest text")
        closePicker()
        expect(button("values-texture"), toRead: "Crumbly; Moist; Soft; Springy")
        keepScreenshot(named: "Values in the largest text")

        openTagField()
        type("fav", into: tagField)
        #if os(iOS)
            // The field stays in sight above what it offers.
            wait(until: "the field is between the bar and the keyboard") {
                app.navigationBars.firstMatch.frame.maxY <= tagField.frame.minY
                    && tagField.frame.maxY <= app.keyboards.firstMatch.frame.minY
            }
        #endif
        keepScreenshot(named: "Tags in the largest text")
        press(row("suggested-tag", reading: "favorite, existing tag"))
        wait(until: "the suggested tag is on the page") { tagNames.contains("favorite") }
    }
}

extension BookTestCase {
    @MainActor fileprivate var tagField: XCUIElement { element("tag-field") }

    /// The button of this kind with these words.
    @MainActor
    fileprivate func row(_ identifier: String, reading words: String) -> XCUIElement {
        app.buttons.matching(identifier: identifier)
            .matching(NSPredicate(format: "label == %@", words)).firstMatch
    }

    @MainActor
    fileprivate func openPicker(_ kind: String) {
        scrollIntoReach(button("values-\(kind)"))
        press(button("values-\(kind)"))
        wait(until: "the picker is open") { element("picker-title").exists }
    }

    @MainActor
    fileprivate func closePicker() {
        press(button("picker-done"))
        wait(until: "the picker is closed") { !element("picker-title").exists }
    }

    #if os(iOS)
        @MainActor fileprivate var keyboardTop: CGFloat { app.keyboards.firstMatch.frame.minY }

        /// A simulator that hides its keyboard still says that there is one, so this asks for
        /// the room that one takes.
        @MainActor fileprivate var isKeyboardUp: Bool {
            app.keyboards.firstMatch.exists
                && keyboardTop < app.windows.firstMatch.frame.maxY - 150
        }

        @MainActor
        fileprivate func turn(_ orientation: UIDeviceOrientation) {
            XCUIDevice.shared.orientation = orientation
            let window = app.windows.firstMatch
            wait(until: "the phone is turned") {
                orientation.isPortrait == (window.frame.width < window.frame.height)
            }
        }
    #endif

    /// An empty field goes as the typing ends, and the button that opens it is back.
    @MainActor
    fileprivate func waitUntilTagFieldCloses() {
        wait(until: "the tags field is closed") {
            button("open-tag-field").exists && !tagField.exists
        }
    }

    /// A button opens the field, which then has the cursor.
    @MainActor
    fileprivate func openTagField() {
        let opener = tagField.exists ? tagField : button("open-tag-field")
        scrollIntoReach(opener)
        press(opener)
    }
}
