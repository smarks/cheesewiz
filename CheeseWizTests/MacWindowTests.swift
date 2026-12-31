#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftData
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// The app's own window content in a window, with real events. It stands in for UI tests,
    /// which a Mac runs only when its owner has allowed them.
    @MainActor
    struct MacWindowTests {
        // MARK: The keys

        @Test func theFirstKeyPressedDoesNotReplaceTheName() async throws {
            let test = try TestOpenBook(cheeses: "Brie", "Comté")
            let brie = try #require(test.book.lastPage)
            let window = try await window(showing: test.book)
            defer { window.close() }
            try window.press("x")
            #expect(brie.name == "Brie")
            // Nor after a menu has been open.
            window.letItsPageAnswer()
            try window.press("x")
            #expect(brie.name == "Brie")

            // The same key does reach a field that has been opened, behind the last letter.
            try await window.edit("cheese-name")
            try window.press("x")
            #expect(brie.name == "Briex")
        }

        /// `TypingTests` has the same for iPhone, with its keyboard.
        @Test func theLineBeingTypedStaysAboveTheFootOfALowWindow() async throws {
            let window = try await window(showing: TestOpenBook(cheeses: "Brie").book)
            defer { window.close() }
            let description = try await window.edit("cheese-description")
            window.setContentSize(NSSize(width: 640, height: 480))
            let page = try #require(window.contentView?.all(NSScrollView.self).first)
            for line in 1...10 {
                description.insertText(
                    "Line \(line)\n",
                    replacementRange: description.selectedRange()
                )
                try await wait {
                    // Of no height when it is out of sight.
                    let cursor = window.convertFromScreen(
                        description.firstRect(
                            forCharacterRange: description.selectedRange(),
                            actualRange: nil
                        )
                    )
                    return cursor.height > 0 && cursor.minY >= page.contentInsets.bottom
                }
            }
        }

        // MARK: Undo

        /// Letter by letter, while a field is open. The name has an undo manager of its own,
        /// which can go on to the window's when it has nothing left. A field that is closed
        /// has nothing more for the Mac's Undo; the arrow beside it has the whole text.
        @Test func theBookKeepsWhatUndoAndRedoShow() async throws {
            let test = try TestOpenBook(cheeses: "Brie")
            let cheese = try #require(test.book.lastPage)
            cheese.changeAbout(to: "Soft")
            let window = try await window(showing: test.book)
            defer { window.close() }
            func expectBoth(_ expected: [String], after step: Comment) async throws {
                #expect([cheese.name, cheese.about] == expected, step)
                try await wait {
                    ["cheese-name", "cheese-description"]
                        .map { window.elements($0).first?.value } == expected
                }
            }

            let ofWindow = try #require(window.undoManager)
            try await typeOver("cheese-description", in: window)
            ofWindow.undo()
            try await expectBoth(["Brie", "Soft"], after: "undo in the description")
            ofWindow.redo()
            try await expectBoth(["Brie", "x"], after: "redo in the description")

            let ofName = try #require(await typeOver("cheese-name", in: window).undoManager)
            ofName.undo()
            try await expectBoth(["Brie", "x"], after: "undo in the name")
            try await wait { !ofWindow.canUndo }
            try await expectBoth(["Brie", "x"], after: "undo with the description closed")
            ofName.redo()
            try await expectBoth(["x", "x"], after: "redo in the name")
        }

        @discardableResult
        private func typeOver(
            _ identifier: String, in window: NSWindow
        ) async throws -> NSTextView {
            let editor = try await window.edit(identifier)
            editor.selectAll(nil)
            editor.insertText("x", replacementRange: editor.selectedRange())
            return editor
        }

        // MARK: The one window

        /// Command-N is for a new cheese, and the book has no use for a second window.
        @Test func noMenuMakesAnotherWindow() {
            func items(of menu: NSMenu?) -> [NSMenuItem] {
                (menu?.items ?? []).flatMap { [$0] + items(of: $0.submenu) }
            }
            let all = items(of: NSApp.mainMenu)
            #expect(all.contains { $0.keyEquivalent == "q" })
            #expect(!all.contains { $0.keyEquivalent == "n" })
        }

        /// The app these tests run in has its own window. A Cancel after that was closed has
        /// to bring it back, and SwiftUI lets only the window say how.
        @Test func theAppCanShowItsWindowAgain() async throws {
            func shown() -> NSWindow? {
                NSApp.windows.first {
                    $0.identifier?.rawValue == CheeseWizApp.windowIdentifier && $0.isVisible
                }
            }
            let delegate = try #require(NSApp.delegate as? NSObject)
            let saveGuard = try #require(
                delegate.forwardingTarget(
                    for: #selector(NSApplicationDelegate.applicationDidResignActive)
                ) as? SaveGuard
            )
            // The app quits when no window is left, and the other tests with it.
            let other = window(of: BookOpener { try TestOpenBook().book })
            defer { if shown() != nil { other.close() } }
            try await wait { shown() != nil }
            shown()?.close()
            try #require(shown() == nil)
            saveGuard.showWindow()
            try await wait { shown() != nil }
        }

        // MARK: What VoiceOver is told

        /// The tests below ask for elements in a way of their own, whose measure has to be
        /// that of a click.
        @Test func anElementIsWhereItsFieldIs() async throws {
            let window = try await window(showing: TestOpenBook(cheeses: "Brie").book)
            defer { window.close() }
            try await window.edit("cheese-name")
            let field = try #require(window.contentView?.all(NSTextField.self).first)
            let element = try #require(
                SpokenElement.all().first { $0.identifier == "cheese-name" })
            let onScreen = window.convertToScreen(field.convert(field.bounds, to: nil))
            let top = try #require(NSScreen.screens.first).frame.maxY
            #expect(element.frame.midX == onScreen.midX)
            #expect(element.frame.midY == top - onScreen.midY)
        }

        @Test func everyFieldSaysWhatItIsFor() async throws {
            let window = try await window(showing: TestOpenBook(cheeses: "Brie").book)
            defer { window.close() }
            func fields() -> [String?] {
                SpokenElement.all()
                    .filter { [kAXTextFieldRole, kAXTextAreaRole].contains($0.role) }
                    .map(\.label)
            }
            // At rest the others are words with the same names, and none is to be typed in.
            #expect(fields() == ["Search"])
            #expect(window.elements("cheese-name").map(\.label) == ["Name"])
            #expect(window.elements("cheese-description").map(\.label) == ["Description"])
            try await window.edit("cheese-name")
            #expect(fields() == ["Name", "Search"])
            try await window.edit("cheese-description")
            try await wait { fields() == ["Description", "Search"] }
            try window.click(#require(window.elements("open-tag-field").first))
            try await wait { fields() == ["Add a tag", "Search"] }
        }

        /// UI tests read the value of an element as VoiceOver does.
        @Test func aLineReadAsOneElementHasAValue() async throws {
            let window = try await window(showing: FixtureBook.cheeses.open())
            defer { window.close() }
            let elements = SpokenElement.all()
            let milk = try #require(elements.first { $0.identifier == "values-milk" })
            #expect(milk.label == "Milk")
            #expect(milk.value == "Cow")
            let summary = try #require(elements.first { $0.identifier == "summary" })
            #expect(summary.value == "Rated 5 out of 5, 1 tasting, 0 makes")
        }

        @Test func aTroubleIsToldEachTimeItHappens() async throws {
            let test = try TestOpenBook(cheeses: "Brie")
            var told: [String] = []
            let window = try await window(showing: test.book, announcer: Announcer { told.append($0) })
            defer { window.close() }
            test.disk.isFull = true
            test.book.addCheese()
            try await wait { told.count == 1 }
            try test.book.dealWith(#require(test.book.troubles.first))
            try await wait { told.count == 2 }
            #expect(told.allSatisfy { $0.hasPrefix("Your last change is not saved.") })
        }

        /// Both of its arrows are disabled, and have nothing else to say why.
        @Test func aPageWithNoNumberSaysWhy() async throws {
            let test = try TestOpenBook(cheeses: "Brie")
            test.disk.isUnreadable = true
            test.book.addCheese()
            let window = try await window(showing: test.book)
            defer { window.close() }
            let position = SpokenElement.all().first { $0.identifier == "page-position" }
            #expect(
                position?.value == "This page has no number until the book can be read again."
            )
        }

        /// `BookOpenerTests` has the error that a damaged store comes with.
        @Test func aBookThatWillNotOpenSaysWhyInWords() async throws {
            let window = window(of: BookOpener { throw SwiftDataError.loadIssueModelContainer })
            defer { window.close() }
            let reason = String(localized: .reasonStoreUnreadable)
            try await wait { SpokenElement.all().contains { $0.value == reason } }
        }

        // MARK: Leaving

        /// And so asks for whatever a quit asks for.
        @Test func closingTheWindowQuits() {
            #expect(NSApp.delegate?.applicationShouldTerminateAfterLastWindowClosed?(NSApp) == true)
        }

        @Test func aQuitThatWouldLoseAChangeIsStoppedUnlessTheReaderInsists() throws {
            let test = try TestOpenBook(cheeses: "Brie")
            var answers: [UnsavedChangeAlert.Answer] = [.tryAgain, .goBack, .leaveUnsaved]
            let saveGuard = SaveGuard(opener: BookOpener { test.book }) { trouble in
                #expect(trouble.error is DiskIsFull)
                return answers.removeFirst()
            }
            var windowsShown = 0
            saveGuard.showWindow = { windowsShown += 1 }
            test.disk.isFull = true
            try test.book.rename(#require(test.book.lastPage), to: "Feta")
            #expect(saveGuard.applicationShouldTerminate(NSApp) == .terminateCancel)
            #expect(windowsShown == 1)
            #expect(test.book.troubles.map(\.kind) == [.saving])
            #expect(answers == [.leaveUnsaved])
            #expect(saveGuard.applicationShouldTerminate(NSApp) == .terminateNow)

            test.disk.isFull = false
            #expect(saveGuard.applicationShouldTerminate(NSApp) == .terminateNow)
            #expect(try test.savedNames() == ["Feta"])
        }

        @Test func aQuitThatWouldLosePhotosIsStoppedUnlessTheReaderInsists() throws {
            let test = try TestOpenBook(cheeses: "Brie")
            let brie = try #require(test.book.lastPage)
            var asked: [Int] = []
            var answers = [false, true]
            let saveGuard = SaveGuard(
                opener: BookOpener { test.book },
                leavesPhotos: { count in
                    asked.append(count)
                    return answers.removeFirst()
                },
                ask: { _ in .goBack }
            )
            #expect(saveGuard.applicationShouldTerminate(NSApp) == .terminateNow)
            let imports = test.book.photoImports
            imports.add([.neverComing(), .neverComing()], to: .cheese(brie), in: test.book)
            #expect(saveGuard.applicationShouldTerminate(NSApp) == .terminateCancel)
            #expect(saveGuard.applicationShouldTerminate(NSApp) == .terminateNow)
            #expect(asked == [2, 2])
            imports.cancel(for: .cheese(brie))
            #expect(saveGuard.applicationShouldTerminate(NSApp) == .terminateNow)
            #expect(asked.count == 2)
        }

        /// The app these tests run in, asked as the Mac asks it.
        @Test func theAppItselfSavesWhenItIsLeftAndWhenItQuits() throws {
            guard case .open(let book) = BookOpener.atLaunch.state else {
                Issue.record("the app has no book open")
                return
            }
            book.addCheese()
            let cheese = try #require(book.lastPage)
            book.rename(cheese, to: "Left")
            #expect(book.hasUnsavedEdits)
            NotificationCenter.default.post(
                name: NSApplication.didResignActiveNotification,
                object: NSApp
            )
            #expect(!book.hasUnsavedEdits)

            book.rename(cheese, to: "Quit")
            #expect(NSApp.delegate?.applicationShouldTerminate?(NSApp) == .terminateNow)
            #expect(!book.hasUnsavedEdits)
            book.delete(cheese)
        }

        // MARK: Working a window

        private func window(
            showing book: OpenBook,
            height: CGFloat = 860,
            announcer: Announcer = Announcer { _ in }
        ) async throws -> NSWindow {
            let opener = BookOpener { book }
            let window = window(of: opener, height: height, announcer: announcer)
            try await wait { !window.elements("cheese-name").isEmpty }
            return window
        }

        private func window(
            of opener: BookOpener,
            height: CGFloat = 860,
            announcer: Announcer = Announcer { _ in }
        ) -> NSWindow {
            .showing(
                BookRoot(opener: opener).environment(\.announcer, announcer),
                height: height
            )
        }
    }
#endif
