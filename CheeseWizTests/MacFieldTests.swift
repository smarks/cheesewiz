#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// Texts that wait for their pencil, in a window with real clicks and keys.
    @MainActor
    struct MacFieldTests {
        private let log: LogFixture
        private var book: OpenBook { log.book }

        init() throws { log = try LogFixture() }

        /// Over only when it is cancelled, so that what saves is that the field is left.
        private static let endlessPause = TypingPause {
            do {
                try await Task.sleep(for: .seconds(86_400))
            } catch {
                // Cancelled, which is all that ends a sleep early.
            }
        }

        private func window(showing screen: Screen? = nil) async throws -> NSWindow {
            book.turn(to: log.cheese)
            if let screen { book.open(screen) }
            let window = NSWindow.showing(
                BookRoot(opener: BookOpener { [book] in book })
                    .environment(\.typingPause, Self.endlessPause),
                height: 1_000
            )
            try await wait { !window.elements("page-title").isEmpty || screen == nil }
            return window
        }

        private func press(_ identifier: String, in window: NSWindow) async throws {
            try await window.clickAtRest { window.elements(identifier).first }
        }

        // MARK: Leaving saves

        private enum WayOut: CaseIterable {
            case checkMark, otherField, picker, screen, arrow, contents, home, otherApp

            @MainActor
            func take(in book: OpenBook, press: (String) async throws -> Void) async throws {
                switch self {
                case .checkMark: try await press("finish-cheese-name")
                case .otherField: try await press("edit-cheese-description")
                case .picker: try await press("values-milk")
                case .screen: try await press("tasting-count")
                case .arrow: book.turnPage(.next)
                case .contents: book.openContents()
                case .home: book.openHome()
                case .otherApp:
                    let saveGuard = SaveGuard(opener: BookOpener { book }) { _ in .goBack }
                    saveGuard.applicationDidResignActive(
                        Notification(name: NSApplication.didResignActiveNotification))
                }
            }
        }

        @Test(arguments: WayOut.allCases)
        private func aTextIsOnTheDiskHoweverItsFieldIsLeft(by way: WayOut) async throws {
            log.test.records.addCheese(named: "Zamorano")
            book.change { _ in }
            let window = try await window()
            defer { window.close() }
            try await window.edit("cheese-name")
            try window.press("x")
            #expect(book.hasUnsavedEdits)
            try await way.take(in: book) { try await press($0, in: window) }
            try await wait { !book.hasUnsavedEdits }
            #expect(try log.test.savedNames().contains("Tomme de Savoiex"))
            // Another app in front is no end of the typing.
            try await wait {
                window.elements("finish-cheese-name").isEmpty == (way != .otherApp)
            }
        }

        // MARK: The cursor

        /// The button is under the journal, and the note comes after those of other days.
        @Test func aNewNoteOfTheJournalIsOpenedWithTheCursorInIt() async throws {
            let window = try await window(showing: .batch(log.batch))
            defer { window.close() }
            let count = book.snapshot.journalEntries(of: log.batch).count
            try await press("add-note", in: window)
            try await wait {
                window.firstResponder is NSTextView
                    && !window.elements("finish-journal-text").isEmpty
            }
            try window.press("x")
            let notes = book.snapshot.journalEntries(of: log.batch)
            #expect(notes.count == count + 1)
            #expect(notes.filter { $0.text == "x" }.count == 1)
        }

        // MARK: Undo and Redo

        @Test func whatIsPutBackAtRestIsSaved() async throws {
            let window = try await window(showing: .batch(log.batch))
            defer { window.close() }
            let (before, after) = ("Raw cow, local dairy", "Raw cow, local dairyx")
            #expect(window.elements("undo-milk-source").isEmpty)
            try await window.edit("milk-source")
            try window.press("x")
            try await press("finish-milk-source", in: window)
            for (button, text) in [("undo", before), ("redo", after), ("undo", before)] {
                try await press("\(button)-milk-source", in: window)
                #expect(log.batch.milkSource == text)
                #expect(!book.hasUnsavedEdits)
                try await wait { window.elements("milk-source").first?.value == text }
            }
            #expect(window.elements("redo-milk-source").first?.label == "Redo changes to milk source")
        }

        /// A record that is gone cannot be read, and the text it had is not to come back.
        @Test func anEntryIsDeletedWithItsFieldOpenAndAnotherWithUndoBesideIt() async throws {
            let window = try await window(showing: .tastings(log.cheese))
            defer { window.close() }
            for (count, leaves) in [(1, true), (0, false)] {
                try await window.edit("tasting-notes")
                try window.press("x")
                if leaves { try await press("finish-tasting-notes", in: window) }
                try await wait { !window.elements("undo-tasting-notes").isEmpty }
                let first = try #require(book.snapshot.tastings(of: log.cheese).first)
                book.change { try $0.delete(first) }
                try await wait { window.elements("tasting-notes").count == count }
                #expect(window.elements("undo-tasting-notes").isEmpty)
                #expect(window.elements("finish-tasting-notes").isEmpty)
            }
        }

        /// A name of only spaces is dropped as the field is left, and Redo would only bring the
        /// refusal back. A window behind another has the cursor in the field without
        /// `FocusState` saying so. Merge drops the name before the field closes.
        @Test(arguments: [false, true], ["finish-value-name", "merge-value"])
        func aNameThatWasRefusedIsNotOffered(
            behindAnotherWindow isBehind: Bool, by button: String
        ) async throws {
            let tag = try #require(book.kinds.kind(forKey: "tag"))
            let value = try #require(book.change { try $0.value(ofKind: tag, named: "gift") })
            // To merge with.
            book.change { _ = try $0.value(ofKind: tag, named: "for a party") }
            let editor = ValueEditor(book: book, kind: tag, value: value)
            let window = NSWindow.showing(
                NavigationStack { ValueScreen(editor: editor) { _ in } }
                    .environment(\.typingPause, Self.endlessPause)
            )
            defer { window.close() }
            let other = NSWindow.showing(Text(verbatim: "Another"))
            defer { other.close() }
            (isBehind ? other : window).makeKeyAndOrderFront(nil)
            let typing = try await window.edit("value-name")
            typing.selectAll(nil)
            typing.insertText(" ", replacementRange: typing.selectedRange())
            try await press(button, in: window)
            try await wait { window.elements("value-name").first?.value == "gift" }
            #expect(window.elements("undo-value-name").isEmpty)
            #expect(window.elements("redo-value-name").isEmpty)
        }
    }
#endif
