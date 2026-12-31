import XCTest

/// The gallery of a cheese and the viewer. The book is `FixtureBook.photos`: two photos of
/// the cheese, one on a tasting and one, with no caption, on a journal note.
final class PhotoGalleryTests: BookTestCase {
    @MainActor private var photos: XCUIElementQuery {
        app.buttons.matching(identifier: "gallery-photo")
    }
    @MainActor private var captions: [String] {
        photos.allElementsBoundByIndex.map(\.label)
    }
    @MainActor private var viewed: XCUIElement { element("viewer-picture") }
    @MainActor private var state: XCUIElement { element("gallery-state") }

    @MainActor
    private func photo(_ caption: String) -> XCUIElement {
        photos.matching(NSPredicate(format: "label BEGINSWITH %@", caption)).firstMatch
    }

    @MainActor
    private func openGallery(inLargestText: Bool = false, animates: Bool = false) {
        launchWithPhotoFiles(.photos, inLargestText: inLargestText, animates: animates)
        wait(until: "all four photos are in the book") {
            button("show-all-photos").label == "Show all photos, 4 photos"
        }
        if inLargestText { scrollIntoReach(button("show-all-photos")) }
        press(button("show-all-photos"))
        wait(until: "the gallery shows them") { photos.count == 4 }
    }

    /// Chooses these photos and no others, the way each system does it.
    @MainActor
    private func choose(_ captions: String...) {
        #if os(macOS)
            photo(captions[0]).click()
            XCUIElement.perform(withKeyModifiers: .command) {
                for caption in captions.dropFirst() { photo(caption).click() }
            }
        #else
            press(button("select-photos"))
            for caption in captions { press(photo(caption)) }
        #endif
    }

    @MainActor
    private func view(_ photo: XCUIElement) {
        #if os(macOS)
            photo.doubleClick()
        #else
            press(photo)
        #endif
        wait(until: "the viewer is open") { viewed.exists }
    }

    @MainActor
    func testPhotosAreAddedSortedAndOneIsMadeTheDefault() {
        openGallery()
        XCTAssertEqual(captions.first, "With figs, Tasting, \(day(of: "With figs"))")
        chooseFiles()
        wait(until: "two more are there") { photos.count == 6 }
        press(button("photo-refused-dismiss"))
        // The latest first, and the one with no date last.
        XCTAssertEqual(
            ["With figs", "Wedge", "Cut open", "Rind", "Photo taken", "A whole wheel"]
                .filter { photo($0).exists },
            captions.map { label in
                ["With figs", "Wedge", "Cut open", "Rind", "Photo taken", "A whole wheel"]
                    .first { label.hasPrefix($0) } ?? label
            }
        )
        XCTAssertTrue(photo("Cut open").label.contains("Stands for the page"))
        keepScreenshot(named: "Gallery by date")

        choose("Name", in: element("photo-order"))
        wait(until: "they are in the order of their names") {
            captions.first?.hasPrefix("A whole wheel") == true
        }
        XCTAssertTrue(captions[5].hasPrefix("Photo taken"), captions[5])

        choose("Rind")
        expect(state, toRead: "1 photo chosen. The star makes it stand for the page.")
        press(button("make-default"))
        wait(until: "the star is on Rind") {
            photo("Rind").label.contains("Stands for the page")
        }
        XCTAssertFalse(photo("Cut open").label.contains("Stands for the page"))
        XCTAssertFalse(button("make-default").isEnabled)
        keepScreenshot(named: "Another photo made the default")
        goBack()
        expect(element("page-picture"), toRead: "Rind")
    }

    @MainActor
    func testAPhotoIsViewedGivenACaptionAndDeletedWithAnother() {
        openGallery()
        view(photo("Cut open"))
        expect(viewed, toRead: "Cut open")
        expect(element("viewer-position"), toRead: "2 of 4")
        keepScreenshot(named: "Viewer")
        press(button("next-photo"))
        wait(until: "the note's photo is there") { viewed.label.hasPrefix("Photo taken") }
        let caption = element("photo-caption")
        edit(caption)
        type("urd ", into: caption)
        // While the cursor is in the caption, Delete takes a letter and no photo, and the arrow
        // keys move the cursor and turn no photo.
        app.typeText(XCUIKeyboardKey.delete.rawValue)
        for _ in 1...3 { app.typeKey(.leftArrow, modifierFlags: []) }
        app.typeText("C")
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeText("\n")
        expect(viewed, toRead: "Curd")
        press(button("next-photo"))
        expect(viewed, toRead: "A whole wheel")
        XCTAssertFalse(button("next-photo").isEnabled)
        press(button("close-viewer"))
        wait(until: "the new caption is in the gallery") { photo("Curd").exists }

        choose("Curd", "A whole wheel")
        expect(state, toRead: "2 photos chosen. Only one can stand for the page.")
        XCTAssertFalse(button("make-default").isEnabled)
        press(button("delete-photos"))
        wait(until: "it asks first") { app.staticTexts["Delete 2 photos?"].exists }
        keepScreenshot(named: "Asked before deleting two")
        press(app.buttons["Delete 2 photos"].firstMatch)
        wait(until: "both are gone") { photos.count == 2 }
        XCTAssertFalse(photo("Curd").exists)
    }

    /// The license of a photo that came with the app asks for its author's name and its own on
    /// the page, and links are one press from there.
    @MainActor
    func testAPagesPictureOpensInTheViewerWithItsCreditAndLinks() {
        launch(.firstLaunch)
        let credit = element("photo-credit")
        wait(until: "the credit is on the page") { credit.exists }
        let words = words(of: credit)
        XCTAssertNotNil(
            words.firstMatch(of: /Photo: .+ · (CC|Public domain)/), "the credit reads “\(words)”")
        #if os(macOS)
            doublePress(element("page-picture"))
        #else
            press(element("page-picture"))
        #endif
        wait(until: "the viewer is open") { viewed.exists }
        for link in ["photo-license", "photo-source"] {
            wait(until: "\(link) is in reach") { element(link).exists && element(link).isHittable }
        }
        keepScreenshot(named: "Viewer, starter photo")
        press(button("close-viewer"))
        wait(until: "the page is back") { !viewed.exists }
    }

    /// The fixture's tasting is dated with the day the test runs.
    @MainActor
    private func day(of caption: String) -> String {
        photo(caption).label.components(separatedBy: "Tasting, ").last ?? ""
    }

    #if os(iOS)
        @MainActor
        func testTheViewerIsSwipedAndZoomed() {
            openGallery(animates: true)
            view(photo("With figs"))
            viewed.swipeLeft()
            expect(viewed, toRead: "Cut open")
            // Zoomed in, a swipe moves the picture and not on to the next.
            viewed.doubleTap()
            viewed.swipeLeft()
            keepScreenshot(named: "Viewer, zoomed")
            expect(viewed, toRead: "Cut open")
            viewed.doubleTap()
            XCUIDevice.shared.orientation = .landscapeLeft
            wait(until: "the device is on its side") {
                let screen = app.windows.firstMatch.frame
                return screen.width > screen.height
            }
            expect(viewed, toRead: "Cut open")
            keepScreenshot(named: "Viewer, on its side")
            XCUIDevice.shared.orientation = .portrait
        }

        /// The app is ended each time, so that only what is on the disk comes back.
        @MainActor
        func testAHalfTypedCaptionIsKeptWhenTheAppIsLeftAndOnTheNextPhoto() {
            launchWithPhotoFiles(.newOnDisk, savesAtPauses: false)
            chooseFiles()
            wait(until: "both photos are on the page") {
                button("show-all-photos").label == "Show all photos, 2 photos"
            }
            typeInTheCaptionOfThePagesPicture(" half")
            leaveAndEndTheApp()
            launch(.keptOnDisk, savesAtPauses: false)
            expectThePagesPictureToBeCalled("half")

            typeInTheCaptionOfThePagesPicture(" more")
            viewed.swipeLeft()
            expect(element("viewer-position"), toRead: "2 of 2")
            wait(until: "the caption of the other photo is at rest") {
                button("edit-photo-caption").exists && !app.keyboards.firstMatch.exists
            }
            app.terminate()
            launch(.keptOnDisk, savesAtPauses: false)
            expectThePagesPictureToBeCalled("more")
        }

        @MainActor
        private func typeInTheCaptionOfThePagesPicture(_ text: String) {
            press(element("page-picture"))
            edit(element("photo-caption"))
            type(text, into: element("photo-caption"))
        }

        @MainActor
        private func expectThePagesPictureToBeCalled(_ words: String) {
            let picture = element("page-picture")
            wait(until: "“\(words)” is in the caption") {
                picture.exists && picture.label.contains(words)
            }
        }

        @MainActor
        func testChosenPhotosReachTheShareSheet() {
            openGallery()
            choose("With figs", "Cut open")
            choose("Share…", in: element("export-photos"))
            let sheet = app.otherElements["ActivityListView"].firstMatch
            wait(until: "the share sheet is open") { sheet.exists }
            keepScreenshot(named: "Share sheet")
        }

        @MainActor
        func testTheGalleryAndTheViewerWorkInTheLargestText() {
            openGallery(inLargestText: true)
            choose("With figs")
            keepScreenshot(named: "Largest text, gallery")
            let screen = app.windows.firstMatch.frame
            for control in ["delete-photos", "make-default", "select-photos"] {
                XCTAssertTrue(button(control).isHittable, control)
                XCTAssertTrue(screen.contains(button(control).frame), control)
            }
            press(button("select-photos"))
            view(photo("With figs"))
            keepScreenshot(named: "Largest text, viewer")
            XCTAssertTrue(element("photo-caption").isHittable)
            XCTAssertTrue(button("edit-photo-caption").isHittable)
            press(button("close-viewer"))
        }
    #endif
}
