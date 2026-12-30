#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// The Settings window of the Mac, worked with real clicks. Its pages are those of iPhone
    /// and iPad, so this shows for them too that each says what it should.
    @MainActor
    struct MacSettingsTests {
        private let setting: ThemeSetting

        init() throws {
            setting = ThemeSetting(defaults: try TestOpenBook.emptyDefaults())
        }

        private func settings(of book: OpenBook, height: CGFloat = 1_000) -> NSWindow {
            .showing(
                SettingsWindow(opener: BookOpener { book }).themed(by: setting)
                    .environment(\.announcer, Announcer { _ in }),
                width: 560,
                height: height
            )
        }

        private func elements(_ identifier: String) -> [SpokenElement] {
            SpokenElement.all().filter { $0.identifier == identifier }
        }

        /// Clicks a row or a button, and waits for what comes of it.
        private func click(
            _ identifier: String,
            in window: NSWindow,
            untilThereIs expected: String
        ) async throws {
            try await wait { !elements(identifier).isEmpty }
            try window.click(identifier)
            try await wait { !elements(expected).isEmpty }
        }

        // MARK: Opening it

        /// The app's own menu and its own window, whose size no other test here sees.
        @Test func commandCommaOpensTheSettingsWindow() async throws {
            let menus = NSApp.mainMenu?.items.compactMap(\.submenu) ?? []
            let menu = try #require(menus.first { $0.items.contains { $0.keyEquivalent == "," } })
            let index = try #require(menu.items.firstIndex { $0.keyEquivalent == "," })
            #expect(menu.items[index].keyEquivalentModifierMask == .command)

            menu.performActionForItem(at: index)
            try await wait { !elements("theme-plain").isEmpty }
            let name = "com_apple_SwiftUI_Settings_window"
            let window = try #require(NSApp.windows.first { $0.identifier?.rawValue == name })
            defer { window.close() }
            #expect(window.frame.width >= 500 && window.frame.height >= 600)
        }

        @Test func aBookThatWillNotOpenLeavesSettingsWithTheReason() async throws {
            let window = NSWindow.showing(
                SettingsWindow(opener: BookOpener { throw BundledFileError.notFound("a file") })
                    .themed(by: setting)
            )
            defer { window.close() }
            let reason = String(localized: .reasonFileMissing)
            try await wait { SpokenElement.all().contains { $0.value == reason } }
        }

        // MARK: The theme

        @Test func aThemeAppliesAtOnceInEveryWindow() async throws {
            let test = try TestOpenBook(cheeses: "Brie")
            let book = NSWindow.showing(
                BookRoot(opener: BookOpener { test.book }).themed(by: setting)
            )
            defer { book.close() }
            let settings = settings(of: test.book)
            defer { settings.close() }
            for window in [book, settings] { window.appearance = NSAppearance(named: .aqua) }
            let notebook = try paper(of: book)
            #expect(try paper(of: settings) == notebook)

            try settings.click("theme-plain")
            try await wait { setting.theme.id == "plain" }
            try await wait { try paper(of: book) != notebook }
            try await wait { try paper(of: settings) == paper(of: book) }
            // It says which is in use, and that one is no button to press.
            try await wait {
                elements("theme-plain").first?.label == "Plain, In use"
                    && elements("theme-notebook").first?.label == "Notebook"
            }
        }

        /// The color at the foot of the window's left edge.
        private func paper(of window: NSWindow) throws -> NSColor? {
            let bitmap = try drawing(of: window)
            return bitmap.colorAt(x: 4, y: bitmap.pixelsHigh / 2)
        }

        // MARK: Lists

        @Test func aListSaysHowManyCheesesUseEachValueAndOpensIt() async throws {
            let book = try FixtureBook.cheeses.open()
            let window = settings(of: book)
            defer { window.close() }
            try await click("list-milk", in: window, untilThereIs: "value")
            let milk = try #require(book.kinds.kind(forKey: "milk"))
            let counts = book.snapshot.values(ofKind: milk).map { value in
                let count = book.snapshot.cheeses(tickedWith: value).count
                return "\(value.name), \(count) \(count == 1 ? "cheese" : "cheeses")"
            }
            #expect(counts.contains("Cow, 2 cheeses"))
            try await wait { elements("value").map(\.label) == counts }

            // An empty field adds nothing, and says so.
            #expect(elements("new-value-problem").first?.value == "Type a name to add it to the list.")

            try await click("value", in: window, untilThereIs: "value-use")
            let uses = elements("value-use").first?.value
            #expect(uses?.hasSuffix("use it.") == true || uses?.hasSuffix("uses it.") == true)
        }

        /// Leaving the app saves by `saveEdits`, while the cursor is still in the field.
        @Test func aNameStillBeingTypedIsTakenWhenTheAppIsLeft() async throws {
            let book = try FixtureBook.cheeses.open()
            let window = settings(of: book)
            defer { window.close() }
            try await click("list-tag", in: window, untilThereIs: "value")
            let tag = try #require(book.kinds.kind(forKey: "tag"))
            let value = try #require(book.snapshot.values(ofKind: tag).first)
            let old = value.name
            try await click("value", in: window, untilThereIs: "value-name")
            func name() -> NSTextField? {
                window.contentView?.all(NSTextField.self).first { $0.stringValue == old }
            }
            try await wait { name() != nil }
            let field = try #require(name())
            window.makeFirstResponder(field)
            let editor = try #require(field.currentEditor() as? NSTextView)
            editor.insertText("a", replacementRange: NSRange(location: 0, length: 0))
            try await wait { elements("value-name").first?.value == "a" + old }
            #expect(value.name == old)

            book.saveEdits()
            #expect(value.name == "a" + old)
            #expect(book.snapshot.value(ofKind: tag, named: "a" + old) == value)
            #expect(window.firstResponder === editor)
        }

        @Test func aNameTypedIsAddedOnce() async throws {
            let book = try FixtureBook.cheeses.open()
            let window = settings(of: book)
            defer { window.close() }
            try await click("list-tag", in: window, untilThereIs: "new-value")
            let tag = try #require(book.kinds.kind(forKey: "tag"))
            let before = book.snapshot.values(ofKind: tag).map(\.name)

            let field = try #require(window.contentView?.all(NSTextField.self).first)
            window.makeFirstResponder(field)
            for key in "aged" { try window.press(key) }
            try await wait { elements("new-value-problem").isEmpty }
            try window.click("add-value")
            try await wait { elements("value").first?.label == "aged, 0 cheeses" }
            #expect(book.snapshot.values(ofKind: tag).map(\.name) == ["aged"] + before)

            // The field is empty again, for the next. The same name is refused, by Return too.
            try await wait { field.stringValue.isEmpty }
            window.makeFirstResponder(field)
            for key in "Aged" { try window.press(key) }
            let reason = "“aged” is in the list already."
            try await wait { elements("new-value-problem").first?.value == reason }
            try window.press(.carriageReturn)
            #expect(book.snapshot.values(ofKind: tag).map(\.name) == ["aged"] + before)
            #expect(book.troubles.isEmpty)
        }

        // MARK: What the app says of itself

        @Test func theCreditsShowAsManyPhotosAsTheListHas() async throws {
            let window = settings(of: try TestOpenBook().book)
            defer { window.close() }
            try await click("photo-credits", in: window, untilThereIs: "photo-credit")
            let credits = try PhotoCredit.bundled()
            let shown = elements("photo-credit").map { $0.value ?? $0.label ?? "" }
            #expect(shown.count == credits.count)
            for (words, credit) in zip(shown, credits) {
                #expect(words.contains(credit.cheese) && words.contains(credit.author))
            }
            #expect(
                elements("region-credit").first?.label
                    == "Region sizes from OpenStreetMap, © OpenStreetMap contributors"
            )
            try await wait { try showsPictures(in: window) }
        }

        /// Whether the strip where the pictures stand has more colors than a drawn page has.
        private func showsPictures(in window: NSWindow) throws -> Bool {
            let bitmap = try drawing(of: window)
            let scale = bitmap.pixelsWide / 560
            var colors: Set<NSColor> = []
            for row in stride(from: 0, to: bitmap.pixelsHigh, by: 4) {
                if let color = bitmap.colorAt(x: 50 * scale, y: row) { colors.insert(color) }
            }
            return colors.count > 60
        }

        @Test func thePrivacyPolicyIsShown() async throws {
            let window = settings(of: try TestOpenBook().book)
            defer { window.close() }
            try await click("privacy-policy", in: window, untilThereIs: "policy-paragraph")
            let paragraphs = try PrivacyPolicy.bundled().paragraphs.filter { !$0.isHeading }
            #expect(elements("policy-paragraph").count == paragraphs.count)
        }

        @Test func theSizeOfTheBookIsShown() async throws {
            let window = settings(of: try TestOpenBook(cheeses: "Brie").book)
            defer { window.close() }
            #expect(elements("cloud-state").first?.value == "This book is on this device only.")
            try await wait { elements("book-size").first?.value?.hasPrefix("It takes up ") == true }
        }

        // MARK: Pictures

        /// Every page of Settings, in one theme and appearance. They are for looking at: the
        /// tests above say what has to be on them.
        @Test(arguments: ["notebook", "plain"], [NSAppearance.Name.aqua, .darkAqua])
        func thePagesAreDrawn(theme: String, in appearance: NSAppearance.Name) async throws {
            try setting.choose(#require(Theme.all.first { $0.id == theme }))
            let book = try FixtureBook.firstLaunch.open()
            try book.delete(#require(book.lastPage))
            let pages = [
                ("list-tag", "new-value"), ("list-milk", "value"),
                ("starter-cheeses", "restore"), ("photo-credits", "photo-credit"),
                ("privacy-policy", "policy-paragraph"),
            ]
            for (row, part) in pages {
                let window = settings(of: book)
                defer { window.close() }
                window.appearance = NSAppearance(named: appearance)
                if row == pages.first?.0 {
                    try await wait { elements("book-size").first?.value?.contains("up") == true }
                    try record(window, named: "Mac settings \(theme) \(appearance.rawValue)")
                }
                try await click(row, in: window, untilThereIs: part)
                if row == "photo-credits" { try await wait { try showsPictures(in: window) } }
                try record(window, named: "Mac \(row) \(theme) \(appearance.rawValue)")
                guard row == "list-milk" else { continue }
                try await click("value", in: window, untilThereIs: "value-use")
                try record(window, named: "Mac value \(theme) \(appearance.rawValue)")
                try await click("merge-value", in: window, untilThereIs: "merge-into")
                let sheet = try #require(window.attachedSheet)
                try record(sheet, named: "Mac merge \(theme) \(appearance.rawValue)")
                window.endSheet(sheet)
            }
        }

        private func drawing(of window: NSWindow) throws -> NSBitmapImageRep {
            let view = try #require(window.contentView)
            view.layoutSubtreeIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            return bitmap
        }

        private func record(_ window: NSWindow, named name: String) throws {
            let image = try drawing(of: window).representation(using: .png, properties: [:])
            Attachment.record(try #require(image), named: "\(name).png")
        }
    }
#endif
