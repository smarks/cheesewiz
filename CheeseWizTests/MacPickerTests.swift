#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// The picker and the tags field in a window of the Mac, worked with real keys.
    @MainActor
    struct MacPickerTests {
        private let test: TestOpenBook
        private let cheese: Cheese

        init() throws {
            test = try TestOpenBook(cheeses: "Brie")
            cheese = try #require(test.book.lastPage)
        }

        private func names(ofKind key: String) -> [String] {
            CheeseValues(of: cheese, in: test.book).rows.first { $0.kind.key == key }?.names ?? []
        }

        /// Puts values in the book that no cheese has.
        private func addValues(_ names: String..., ofKind key: String) throws -> AttributeKind {
            let kind = try #require(test.book.kinds.kind(forKey: key))
            test.book.change { book in
                for name in names { _ = try book.value(ofKind: kind, named: name) }
            }
            return kind
        }

        private func page(announcer: Announcer = Announcer { _ in }) -> NSWindow {
            .showing(
                BookRoot(opener: BookOpener { test.book }).environment(\.announcer, announcer)
            )
        }

        private func fields(in window: NSWindow) -> [NSTextField] {
            window.contentView?.all(NSTextField.self) ?? []
        }

        /// Types into a field, and waits until the window offers to add the text.
        @discardableResult
        private func type(
            _ letters: String,
            into field: NSTextField?,
            offeredAs row: String
        ) async throws -> NSTextView {
            let field = try #require(field)
            let window = try #require(field.window)
            window.makeFirstResponder(field)
            for letter in letters { try window.press(letter) }
            try await wait { SpokenElement.all().contains { $0.identifier == row } }
            return try #require(field.currentEditor() as? NSTextView)
        }

        /// The tags field, the only one on the page while all texts are at rest. The plus
        /// opens it.
        private func openedTagField(in page: NSWindow) async throws -> NSTextField {
            if fields(in: page).isEmpty { try page.click("open-tag-field") }
            try await wait { fields(in: page).first?.currentEditor() != nil }
            return try #require(fields(in: page).first)
        }

        /// Types into the tags field.
        @discardableResult
        private func typeTag(_ letters: String, in page: NSWindow) async throws -> NSTextView {
            try await type(letters, into: openedTagField(in: page), offeredAs: "add-new-tag")
        }

        /// The rows VoiceOver says Return chooses.
        private func rowsChosenByReturn() -> [SpokenElement] {
            SpokenElement.all().filter { $0.value == "Return chooses this" }
        }

        // MARK: The keys

        @Test func thePickerIsWorkedWithTheKeysAlone() async throws {
            _ = try addValues("Buffalo", "Cow", "Goat", ofKind: "milk")
            var told: [String] = []
            let page = page(announcer: Announcer { told.append($0) })
            defer { page.close() }
            try page.click("values-milk")
            var opened: NSWindow?
            try await wait {
                opened = NSApp.windows.first {
                    $0.isVisible && $0 !== page && fields(in: $0).first?.currentEditor() != nil
                }
                return opened != nil
            }
            let window = try #require(opened)
            for key in [Character.downArrow, .downArrow, .downArrow, .upArrow] {
                try window.press(key)
            }
            let reached = ["Buffalo", "Cow", "Goat", "Cow"].map { "\($0), not selected" }
            #expect(told == reached)
            // The row says so itself, for a reader who comes upon it.
            try await wait { rowsChosenByReturn().map(\.label) == ["Cow"] }
            // Return would do nothing without the cursor, and no row says otherwise.
            let search = try #require(fields(in: window).first)
            window.makeFirstResponder(nil)
            try await wait { rowsChosenByReturn().isEmpty }
            window.makeFirstResponder(search)
            try await wait { rowsChosenByReturn().map(\.label) == ["Cow"] }
            try window.press(.carriageReturn)
            #expect(names(ofKind: "milk") == ["Cow"])
            #expect(told == reached + ["Cow, selected"])

            try await wait { search.currentEditor() != nil }
            told = []
            for key in [Character.upArrow, .downArrow, .carriageReturn] {
                try window.press(key)
            }
            #expect(told == ["Buffalo, not selected", "Cow, selected", "Cow, not selected"])
            #expect(names(ofKind: "milk").isEmpty)

            try await wait { search.currentEditor() != nil }
            told = []
            for letter in "yak" { try window.press(letter) }
            try window.press(.carriageReturn)
            #expect(names(ofKind: "milk") == ["yak"])
            #expect(told == ["yak, selected"])
        }

        @Test func returnAndACommaAddTagsAndTheFieldStaysOpen() async throws {
            var told: [String] = []
            let page = page(announcer: Announcer { told.append($0) })
            defer { page.close() }
            let field = try await openedTagField(in: page)
            for letter in "gift" { try page.press(letter) }
            #expect(test.book.typedTag?.text == "gift")
            try page.press(.carriageReturn)
            #expect(names(ofKind: "tag") == ["gift"])
            #expect(told == ["On this cheese now: gift"])

            // Empty, with the cursor still in it.
            try await wait { field.currentEditor() != nil && field.stringValue.isEmpty }
            // Pasted, or typed faster than the page is drawn.
            field.currentEditor()?.insertText("a, b, c")
            try await wait { field.stringValue == " c" }
            #expect(names(ofKind: "tag") == ["a", "b", "gift"])
            #expect(told == ["On this cheese now: gift", "On this cheese now: a; b"])

            for letter in ", " { try page.press(letter) }
            try await wait { field.stringValue == " " }
            #expect(names(ofKind: "tag") == ["a", "b", "c", "gift"])
            #expect(field.currentEditor() != nil)
            // Return ends the typing, as in an empty field.
            try page.press(.carriageReturn)
            try await wait { field.currentEditor() == nil && field.stringValue.isEmpty }
            #expect(names(ofKind: "tag") == ["a", "b", "c", "gift"])
        }

        @Test func theArrowsReachASuggestedTagAndReturnAddsIt() async throws {
            _ = try addValues("gift idea", "gift wrap", ofKind: "tag")
            var told: [String] = []
            let page = page(announcer: Announcer { told.append($0) })
            defer { page.close() }
            try await typeTag("gi", in: page)
            for key in [Character.downArrow, .upArrow, .downArrow, .downArrow] {
                try page.press(key)
            }
            let (idea, wrap) = ("gift idea, existing tag", "gift wrap, existing tag")
            #expect(told == [idea, "gi", idea, wrap])
            try await wait { rowsChosenByReturn().map(\.identifier) == ["suggested-tag"] }
            told = []
            try page.press(.carriageReturn)
            #expect(names(ofKind: "tag") == ["gift wrap"])
            #expect(told == ["On this cheese now: gift wrap"])
            #expect(test.book.typedTag == nil)
        }

        /// It picks a word with them.
        @Test func anInputMethodKeepsTheArrows() async throws {
            _ = try addValues("gift idea", ofKind: "tag")
            let milk = try addValues("Cow", "Goat", ofKind: "milk")
            var told: [String] = []
            let announcer = Announcer { told.append($0) }
            let picker = ValuePicker(
                book: test.book, cheese: cheese, kind: milk, lookup: FixturePlaceLookup())
            let sheet = NSWindow.showing(
                AttributePicker(picker: picker).environment(\.announcer, announcer))
            defer { sheet.close() }
            let search = try await type(
                "o", into: fields(in: sheet).first, offeredAs: "picker-add")
            compose("w", in: search)
            try sheet.press(.downArrow)
            #expect(told.isEmpty)
            search.unmarkText()
            try sheet.press(.downArrow)
            #expect(told == ["Cow, not selected"])

            told = []
            let page = page(announcer: announcer)
            defer { page.close() }
            let editor = try await typeTag("g", in: page)
            compose("i", in: editor)
            try page.press(.downArrow)
            #expect(told.isEmpty)
            editor.unmarkText()
            try page.press(.downArrow)
            #expect(told == ["gift idea, existing tag"])
        }

        /// Gives the field letters as an input method does before the word is chosen.
        private func compose(_ letters: String, in editor: NSTextView) {
            editor.setMarkedText(
                letters,
                selectedRange: NSRange(location: letters.utf16.count, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: 0)
            )
        }

        // MARK: Leaving the tags field

        @Test func halfATagStaysUntilTheReaderGoesOnToAnotherField() async throws {
            let page = page()
            defer { page.close() }
            try await typeTag("gi", in: page)
            // Saved as the cursor leaves the field, which shows that the page has seen it go.
            test.book.changeAbout(cheese, to: "Soft")
            page.makeFirstResponder(nil)
            try await wait { !test.book.hasUnsavedEdits }
            #expect(test.book.typedTag?.text == "gi")
            #expect(names(ofKind: "tag").isEmpty)
            // Return would do nothing now, and no row says otherwise.
            try await wait { rowsChosenByReturn().isEmpty }

            try await page.edit("cheese-name")
            try await wait { names(ofKind: "tag") == ["gi"] }
            #expect(test.book.typedTag == nil)
        }

        @Test func openingAPickerMakesATagOfTheText() async throws {
            let page = page()
            defer { page.close() }
            try await typeTag("gi", in: page)
            try page.click("values-milk")
            try await wait { names(ofKind: "tag") == ["gi"] }
        }

        @Test func halfATagStaysWhileAnotherAppIsInFrontAndIsKeptByAQuit() throws {
            let tag = try #require(test.book.kinds.kind(forKey: "tag"))
            let saveGuard = SaveGuard(opener: BookOpener { test.book }) { _ in .goBack }
            test.book.typeTag("gi", ofKind: tag, on: cheese)
            test.book.changeAbout(cheese, to: "Soft")
            saveGuard.applicationDidResignActive(
                Notification(name: NSApplication.didResignActiveNotification))
            #expect(!test.book.hasUnsavedEdits)
            #expect(test.book.typedTag?.text == "gi")

            #expect(saveGuard.applicationShouldTerminate(NSApp) == .terminateNow)
            #expect(names(ofKind: "tag") == ["gi"])
        }

        @Test func theCrossTakesTheTagOffThisCheeseOnly() async throws {
            let book = try FixtureBook.cheeses.open(on: "Comté")
            let comte = try #require(book.lastPage)
            let other = try #require(book.snapshot.cheeses.first { $0 != comte })
            let tag = try #require(book.kinds.kind(forKey: "tag"))
            let favorite = try #require(book.snapshot.value(ofKind: tag, named: "favorite"))
            book.change { try $0.tick(favorite, on: other) }
            let page = NSWindow.showing(BookRoot(opener: BookOpener { book }), height: 1_000)
            defer { page.close() }
            // The first tag of the page is "favorite".
            try page.click("remove-tag")
            try await wait { !book.snapshot.values(tickedOn: comte).contains(favorite) }
            #expect(book.snapshot.values(tickedOn: other).contains(favorite))
        }

        // MARK: What VoiceOver is told

        @Test func eachButtonOfATagSaysWhatItIsFor() throws {
            let book = try FixtureBook.cheeses.open(on: "Comté")
            let window = NSWindow.showing(BookRoot(opener: BookOpener { book }))
            defer { window.close() }
            let elements = SpokenElement.all()
            #expect(
                elements.filter { $0.identifier == "remove-tag" }.map(\.label)
                    == ["Remove the tag favorite", "Remove the tag holiday board"]
            )
            let texture = try #require(elements.first { $0.identifier == "values-texture" })
            #expect(texture.role == kAXButtonRole)
            #expect(texture.label == "Texture")
            #expect(texture.value == "Dense; Firm")
        }

        // MARK: What the picker and the field say

        private func spoken(_ identifier: String) -> [SpokenElement] {
            SpokenElement.all().filter { $0.identifier == identifier }
        }

        private func picker(
            of key: String,
            lookup: any PlaceLookup = FixturePlaceLookup()
        ) throws -> ValuePicker {
            let kind = try #require(test.book.kinds.kind(forKey: key))
            return ValuePicker(book: test.book, cheese: cheese, kind: kind, lookup: lookup)
        }

        /// The fixture's map service answers at once, so the picker here is given none that
        /// answers the second text.
        @Test func thePickerIsLookingUntilTheMapAnswersForTheTextShown() async throws {
            let picker = try picker(of: "region", lookup: LookupOfJuraOnly())
            let sheet = NSWindow.showing(AttributePicker(picker: picker))
            defer { sheet.close() }
            picker.typed = "Jura"
            try await wait { !spoken("picker-place").isEmpty }
            #expect(spoken("picker-map-note").isEmpty)
            picker.typed = "Norm"
            try await wait { spoken("picker-map-note").map(\.value) == ["Looking on the map…"] }
            #expect(spoken("picker-place").isEmpty)
        }

        @Test func thePickerNamesEveryRegionAddedWithoutAPin() async throws {
            let picker = try picker(of: "region", lookup: StandInLookup())
            let sheet = NSWindow.showing(AttributePicker(picker: picker))
            defer { sheet.close() }
            for title in ["Jura", "Norm"] {
                picker.choose(.place(PlaceSuggestion(title: title, subtitle: "France")))
                try await wait { picker.awaitedPlaces.isEmpty }
            }
            let reason = String(localized: PlaceLookupError.notFound.reason)
            let notes = ["Jura, France", "Norm, France"].map {
                "“\($0)” was added with no pin on the map. \(reason)"
            }
            try await wait { spoken("picker-map-note").map(\.value) == notes }
        }

        /// It would do nothing, and says why.
        @Test func aPlaceOnItsWayCannotBeChosenAgain() async throws {
            let jura = PlaceSuggestion(title: "Jura", subtitle: "France")
            let lookup = StandInLookup()
            lookup.answers["Jur"] = .success([jura])
            lookup.holdsPlaces = true
            let picker = try picker(of: "region", lookup: lookup)
            let sheet = NSWindow.showing(AttributePicker(picker: picker))
            defer { sheet.close() }
            func isLooking() -> Bool {
                spoken("picker-place").first?.label?.contains("Looking on the map…") == true
            }
            picker.typed = "Jur"
            try await wait { !spoken("picker-place").isEmpty }
            #expect(!isLooking())
            picker.choose(.place(jura))
            try await wait { lookup.isHolding && isLooking() }
            lookup.release()
            try await wait { !isLooking() }
        }

        /// The page has the row too, but lies under the sheet of an iPhone.
        @Test func whatWentWrongIsSaidInThePicker() async throws {
            let sheet = NSWindow.showing(AttributePicker(picker: try picker(of: "milk")))
            defer { sheet.close() }
            #expect(spoken("trouble").isEmpty)
            test.book.change { _ in throw BookError.emptyName }
            try await wait { !spoken("trouble").isEmpty && !spoken("trouble-remedy").isEmpty }
        }

        @Test func aNameThatShowsNothingIsRefusedInWords() async throws {
            let reason = String(localized: BookError.emptyName.reason)
            let picker = try picker(of: "milk")
            let sheet = NSWindow.showing(AttributePicker(picker: picker))
            defer { sheet.close() }
            picker.typed = "\u{200B}"
            try await wait { spoken("picker-problem").map(\.value) == [reason] }

            let page = page()
            defer { page.close() }
            let tag = try #require(test.book.kinds.kind(forKey: "tag"))
            test.book.typeTag("\u{200B}", ofKind: tag, on: cheese)
            try await wait { spoken("tag-problem").map(\.value) == [reason] }
        }

        @Test func theFieldSaysWhatItCannotOffer() async throws {
            let tag = try addValues("a1", "a2", "a3", "a4", "a5", "a6", "on it", ofKind: "tag")
            let page = page()
            defer { page.close() }
            test.book.typeTag("a", ofKind: tag, on: cheese)
            try await wait {
                SpokenElement.all().contains {
                    $0.value == "1 more tag matches. Type more to narrow them."
                }
            }
            test.book.typeTag("on it", ofKind: tag, on: cheese)
            test.book.addTypedTag()
            test.book.typeTag("on it", ofKind: tag, on: cheese)
            let words = "“on it” is on this cheese already."
            try await wait { SpokenElement.all().contains { $0.value == words } }
        }

        @Test func theNameOfATagOpensContents() async throws {
            let tag = try #require(test.book.kinds.kind(forKey: "tag"))
            test.book.typeTag("gift", ofKind: tag, on: cheese)
            test.book.addTypedTag()
            let page = page()
            defer { page.close() }
            try page.click("tag")
            try await wait { test.book.place == .contents }
        }

        // MARK: Pictures

        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
        func theFieldsAndThePickersAreDrawn(in appearance: NSAppearance.Name) async throws {
            let book = try FixtureBook.cheeses.open(on: "Mozzarella di Bufala Campana")
            let mozzarella = try #require(book.lastPage)
            let tag = try #require(book.kinds.kind(forKey: "tag"))
            let page = NSWindow.showing(BookRoot(opener: BookOpener { book }), height: 1_000)
            defer { page.close() }
            book.typeTag("favor", ofKind: tag, on: mozzarella)
            try record(page, in: appearance, named: "Mac tags")
            page.makeFirstResponder(fields(in: page).last)
            #expect(book.moveAmongSuggestedTags(1))
            try await wait { !rowsChosenByReturn().isEmpty }
            try record(page, in: appearance, named: "Mac tags with one reached")

            let region = try #require(book.kinds.kind(forKey: "region"))
            let picker = ValuePicker(
                book: book, cheese: mozzarella, kind: region, lookup: FixturePlaceLookup())
            picker.typed = "Jur"
            await picker.askMap()
            let sheet = NSWindow.showing(AttributePicker(picker: picker), width: 340, height: 420)
            defer { sheet.close() }
            try record(sheet, in: appearance, named: "Mac picker of regions")
            picker.choose(.place(PlaceSuggestion(title: "Jurassic Coast", subtitle: "England")))
            try await wait { picker.awaitedPlaces.isEmpty }
            try record(sheet, in: appearance, named: "Mac picker without a place")
            picker.typed = ""
            try record(sheet, in: appearance, named: "Mac picker")
        }

        private func record(
            _ window: NSWindow,
            in appearance: NSAppearance.Name,
            named name: String
        ) throws {
            window.appearance = NSAppearance(named: appearance)
            let view = try #require(window.contentView)
            view.layoutSubtreeIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let image = try #require(bitmap.representation(using: .png, properties: [:]))
            Attachment.record(image, named: "\(name) \(appearance.rawValue).png")
        }
    }

    /// Never answers for another text than "Jura".
    private struct LookupOfJuraOnly: PlaceLookup {
        func suggestions(for typed: String) async throws -> [PlaceSuggestion] {
            if typed != "Jura" { try await Task.sleep(for: .seconds(600)) }
            return [PlaceSuggestion(title: "Jura", subtitle: "France")]
        }

        func place(for suggestion: PlaceSuggestion) async throws -> FoundPlace {
            throw PlaceLookupError.notFound
        }
    }

    extension FixtureBook {
        /// The book, open on the page of this name.
        @MainActor
        fileprivate func open(on name: String) throws -> OpenBook {
            let book = try open()
            try book.turn(to: #require(book.snapshot.cheeses.first { $0.name == name }))
            return book
        }
    }
#endif
