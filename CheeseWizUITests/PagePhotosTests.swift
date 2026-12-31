import XCTest

/// The photos of a cheese's page. The files are those of `FixturePhotos` in the app, which
/// stand in for the system's panel: Wedge, one that breaks off in the middle, and Rind.
final class PagePhotosTests: BookTestCase {
    @MainActor private var picture: XCUIElement { element("page-picture") }
    @MainActor private var minus: XCUIElement { button("delete-photo") }
    @MainActor private var showAll: XCUIElement { button("show-all-photos") }
    @MainActor private var refusal: XCUIElement { element("photo-refused") }
    @MainActor private var thumbnails: XCUIElementQuery {
        app.buttons.matching(identifier: "page-thumbnail")
    }

    @MainActor
    private func addFixturePhotos() {
        chooseFiles()
        wait(until: "two photos are on the page") { thumbnails.count == 2 }
    }

    @MainActor
    func testPhotosAreAddedLookedAtAndDeleted() {
        launchWithPhotoFiles(.cheeses)
        wait(until: "the page is there") { minus.exists }
        XCTAssertFalse(minus.isEnabled)
        XCTAssertFalse(showAll.isEnabled)

        addFixturePhotos()
        expect(picture, toRead: "Wedge")
        let reason = words(of: refusal)
        XCTAssertTrue(reason.contains("“Torn.jpg” was not added."), reason)
        XCTAssertTrue(reason.contains("damaged"), reason)
        keepScreenshot(named: "Photos added, one refused")
        press(button("photo-refused-dismiss"))
        wait(until: "the refusal is dismissed") { !refusal.exists }

        XCTAssertTrue(showAll.isEnabled)
        XCTAssertFalse(minus.isEnabled)
        press(thumbnails.element(boundBy: 1))
        expect(picture, toRead: "Rind")
        XCTAssertTrue(thumbnails.element(boundBy: 1).isSelected)
        XCTAssertTrue(minus.isEnabled)

        press(minus)
        press(app.buttons["Cancel"].firstMatch)
        XCTAssertEqual(thumbnails.count, 2)
        press(minus)
        keepScreenshot(named: "Asked before deleting")
        press(app.buttons["Delete photo"].firstMatch)
        wait(until: "the photo is gone") { thumbnails.count == 1 }
        expect(picture, toRead: "Wedge")
        XCTAssertFalse(minus.isEnabled)
    }

    /// Minus deletes the photo that is chosen, and that has to be one of those in sight.
    @MainActor
    func testAPhotoPushedOutOfTheThreeIsNoLongerChosen() {
        launchWithPhotoFiles(.photos)
        wait(until: "all four photos are in the book") {
            showAll.label == "Show all photos, 4 photos"
        }
        XCTAssertEqual(thumbnails.count, 3)
        let standing = picture.label
        press(thumbnails.element(boundBy: 2))
        wait(until: "the third is chosen") { minus.isEnabled }
        XCTAssertNotEqual(picture.label, standing)

        chooseFiles()
        wait(until: "two more are in the book") { showAll.label == "Show all photos, 6 photos" }
        XCTAssertEqual(thumbnails.count, 3)
        XCTAssertFalse(minus.isEnabled)
        XCTAssertFalse(thumbnails.allElementsBoundByIndex.contains(where: \.isSelected))
        expect(picture, toRead: standing)
    }

    @MainActor
    func testThePictureAndTheMapEachFillTheMediaAreaAndGoBack() {
        launchWithPhotoFiles(.cheeses)
        addFixturePhotos()
        let map = button("show-in-maps")
        XCTAssertTrue(map.exists)
        let small = picture.frame.size

        press(button("enlarge-picture"))
        wait(until: "the picture has the map's place") { !map.exists }
        // Mostly higher where the two are one under the other, and mostly wider side by side.
        let large = picture.frame.size
        XCTAssertGreaterThan(large.width * large.height, small.width * small.height * 1.5)
        keepScreenshot(named: "Picture enlarged")
        press(button("enlarge-picture"))
        wait(until: "the map is back") { map.exists }
        XCTAssertEqual(picture.frame.height, small.height, accuracy: 1)

        press(button("enlarge-map"))
        wait(until: "the map has the picture's place") { !picture.exists }
        keepScreenshot(named: "Map enlarged")
        press(button("enlarge-map"))
        wait(until: "the picture is back") { picture.exists }
    }

    /// Photos that did not show until the typing was over were taken for lost.
    @MainActor
    func testPhotosShowWhileTheCursorIsInTheNameAndTheTypingGoesOn() {
        launchWithPhotoFiles(.cheeses)
        press(button("new-cheese-button"))
        type("Zie", into: nameField)
        // Without a press on Done.
        addFixturePhotos()
        XCTAssertTrue(showAll.isEnabled)
        #if os(iOS)
            XCTAssertTrue(button("editing-done").exists)
        #endif
        type("genkäse", into: nameField)
        expect(nameField, toRead: "Ziegenkäse")
        keepScreenshot(named: "Photos while a name is typed")
    }

    #if os(iOS)
        /// On its side a phone has the photos beside the map, and both take less height. The
        /// page of an iPad is as wide either way, and so the picture is as high.
        @MainActor
        func testAnEnlargedPictureTakesTheHeightOfTheTurnedDevice() {
            launchWithPhotoFiles(.cheeses, animates: true)
            addFixturePhotos()
            press(button("photo-refused-dismiss"))
            /// How high it is when it is enlarged with the device held as it is.
            func heightWhenEnlarged() -> CGFloat {
                scrollIntoReach(button("enlarge-picture"))
                press(button("enlarge-picture"))
                wait(until: "the map has made room") { !button("show-in-maps").exists }
                return picture.frame.height
            }
            turn(to: .landscapeLeft)
            let turned = heightWhenEnlarged()
            press(button("enlarge-picture"))
            wait(until: "the map is back") { button("show-in-maps").exists }
            turn(to: .portrait)
            let upright = heightWhenEnlarged()
            if UIDevice.current.userInterfaceIdiom == .pad {
                XCTAssertEqual(turned, upright, accuracy: 1)
            } else {
                XCTAssertLessThan(turned, upright * 0.8)
            }

            turn(to: .landscapeLeft)
            wait(until: "it is as low as the page is now") {
                abs(picture.frame.height - turned) < 1
            }
            keepScreenshot(named: "Picture enlarged, on its side")
            turn(to: .portrait)
            wait(until: "it has its height again") { abs(picture.frame.height - upright) < 1 }
        }

        /// Nothing is cut off or out of reach where words need the whole width.
        @MainActor
        func testTheControlsAreInReachInTheLargestText() {
            launchWithPhotoFiles(.cheeses, inLargestText: true)
            scrollIntoReach(element("add-photos"))
            addFixturePhotos()
            let screen = app.windows.firstMatch.frame
            func expectInReach(_ control: XCUIElement) {
                scrollIntoReach(control)
                XCTAssertTrue(screen.contains(control.frame), "\(control.frame)")
            }
            expectInReach(thumbnails.element(boundBy: 1))
            press(thumbnails.element(boundBy: 1))
            for control in [element("add-photos"), minus, showAll] { expectInReach(control) }
            keepScreenshot(named: "Largest text, controls")
            expectInReach(button("photo-refused-retry"))
            expectInReach(button("photo-refused-dismiss"))
            keepScreenshot(named: "Largest text, refusal")
            press(button("photo-refused-dismiss"))
            wait(until: "the refusal is dismissed") { !refusal.exists }
        }

        /// The words under the small map need the most room in the largest text. Were there
        /// too little, they would scroll in the map's own frame and hold the page still.
        @MainActor
        func testADragOnTheSmallMapScrollsThePageInTheLargestText() {
            launch(.cheeses, inLargestText: true)
            let mapsButton = button("show-in-maps")
            scrollIntoReach(mapsButton)
            keepScreenshot(named: "Largest text, small map")
            let before = mapsButton.frame.minY
            let start = mapsButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(
                forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -150)),
                withVelocity: .slow, thenHoldForDuration: 0.2
            )
            keepScreenshot(named: "Largest text, page dragged by the map")
            let picture = element("enlarge-map").frame
            XCTAssertLessThan(mapsButton.frame.minY, before - 80)
            // The whole map has moved with its words.
            XCTAssertLessThan(picture.minY, before - 80)
        }

        // MARK: The camera

        /// A simulator has none, and neither has a Mac without one.
        @MainActor
        func testWithoutACameraTheMenuDoesNotOfferOne() {
            launch(.cheeses)
            press(element("add-photos"))
            wait(until: "the menu is open") { itemOfOpenMenu("Choose files…").exists }
            XCTAssertFalse(itemOfOpenMenu("Take photo…").exists)
        }

        @MainActor
        func testAPhotoThatIsTakenIsOnThePage() {
            app.launchEnvironment["FIXTURE_CAMERA"] = "allowed"
            launch(.cheeses)
            choose("Take photo…", in: element("add-photos"))
            press(app.buttons["Shutter"].firstMatch)
            wait(until: "the photo is on the page") { thumbnails.count == 1 }
            XCTAssertFalse(app.buttons["Shutter"].exists)
            XCTAssertFalse(refusal.exists)
        }

        @MainActor
        func testARefusedCameraIsToldAndLeadsToSettings() {
            app.launchEnvironment["FIXTURE_CAMERA"] = "refused"
            launch(.cheeses)
            for _ in 1...2 {
                choose("Take photo…", in: element("add-photos"))
                wait(until: "the refusal is told") { refusal.exists }
                XCTAssertTrue(refusal.label.contains("not allowed to use the camera"), refusal.label)
            }
            // The second is told in the same row.
            XCTAssertEqual(app.buttons.matching(identifier: "photo-refused-dismiss").count, 1)
            XCTAssertFalse(app.buttons["Shutter"].exists)
            keepScreenshot(named: "Camera refused")
            press(button("photo-refused-settings"))
            let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
            wait(until: "Settings is open") { settings.state == .runningForeground }
        }
    #endif
}
