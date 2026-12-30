#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// The screens of the logs in a window, with real events.
    @MainActor
    struct MacLogWindowTests {
        // MARK: Typing

        @Test func aPauseSavesAndTheTypingGoesOnWhereItWas() async throws {
            let log = try LogFixture()
            let pause = Pause()
            let window = window(showing: .batch(log.batch), of: log.book, pause: pause)
            defer { window.close() }
            let editor = try await editor(reading: log.note.text, in: window)
            #expect(window.makeFirstResponder(editor))
            editor.setSelectedRange(NSRange(location: 7, length: 0))
            // The next reading of the book will find it.
            log.test.records.addCheese(named: "Brie")

            // No letter is saved while the next may still come.
            for (count, letter) in ["x", "y"].enumerated() {
                let begun = pause.begun
                try press(letter, in: window)
                try await wait { pause.begun > begun }
                #expect(log.book.hasUnsavedEdits, "saved after \(count + 1) letters")
            }
            #expect(log.note.text == "Pressedxy overnight at 20 lb.")

            pause.end()
            try await wait { !log.book.hasUnsavedEdits }
            #expect(log.book.snapshot.cheeses.count == 1, "the book was read at a pause")
            #expect(window.firstResponder === editor)
            #expect(editor.selectedRange() == NSRange(location: 9, length: 0))
            try press("z", in: window)
            #expect(log.note.text == "Pressedxyz overnight at 20 lb.")
        }

        @Test func leavingAFieldSavesItAndReadsTheBook() async throws {
            let log = try LogFixture()
            let pause = Pause()
            let window = window(showing: .tastings(log.cheese), of: log.book, pause: pause)
            defer { window.close() }
            let editor = try await editor(reading: "Saturday market", in: window)
            #expect(window.makeFirstResponder(editor))
            editor.setSelectedRange(NSRange(location: 0, length: 0))
            log.test.records.addCheese(named: "Brie")
            try press("x", in: window)
            #expect(log.tasting.whereBought == "xSaturday market")
            try await wait { pause.begun == 1 }
            #expect(log.book.hasUnsavedEdits)
            window.makeFirstResponder(nil)
            try await wait { !log.book.hasUnsavedEdits }
            #expect(log.book.snapshot.cheeses.count == 2)
        }

        @Test func aCheesesNameIsSavedAtAPauseAndItsPageKeepsItsNumber() async throws {
            let test = try TestOpenBook(cheeses: "Comté")
            let pause = Pause()
            let window = window(showing: nil, of: test.book, pause: pause)
            defer { window.close() }
            // Its page opens with the cursor in the name.
            test.book.addCheese()
            let added = try #require(test.book.lastPage)
            try await wait { test.book.cheeseAwaitingName == nil }
            let editor = window.firstResponder
            try press("a", in: window)
            #expect(added.name == "a")
            try await wait { pause.begun == 1 }
            #expect(test.book.hasUnsavedEdits)

            pause.end()
            try await wait { !test.book.hasUnsavedEdits }
            #expect(try test.savedNames() == ["a", "Comté"])
            #expect(test.book.snapshot.pageNumber(of: added) == 2)
            #expect(window.firstResponder === editor)
            window.makeFirstResponder(nil)
            try await wait { test.book.snapshot.pageNumber(of: added) == 1 }
        }

        // MARK: Dates

        /// A press on an arrow beside a date would change it and so move its entry, and the
        /// next press, with the pointer where it was, would change the date of another.
        @Test func noDateHasArrowsToPress() async throws {
            let log = try LogFixture()
            // Two tastings; and a batch made and opened, with two notes.
            let screens = [(Screen.tastings(log.cheese), 2), (.batch(log.batch), 4)]
            for (screen, count) in screens {
                let window = window(showing: screen, of: log.book)
                defer { window.close() }
                try await wait { datePickers(in: window).count == count }
                for date in datePickers(in: window) {
                    #expect(date.datePickerStyle == .textField)
                }
            }
        }

        @Test func aDateIsTypedThoughItsEntryMoves() async throws {
            let log = try LogFixture()
            let older = LogFixture.daysAgo(118)
            let window = window(showing: .tastings(log.cheese), of: log.book)
            defer { window.close() }
            try await wait { datePickers(in: window).count == 2 }
            let date = try #require(
                datePickers(in: window).first {
                    Day(of: $0.dateValue, in: .current) == log.tasting.day
                }
            )
            try typeDate(into: date)
            try await wait { log.tasting.day == Self.typed }
            let listed = log.book.snapshot.tastings(of: log.cheese)
            #expect(listed.map(\.day) == [older, Self.typed])
        }

        /// The picker works with moments, and the reader can be in any time zone.
        @Test(arguments: ["Pacific/Honolulu", "Europe/Paris", "Pacific/Auckland"])
        func thePickerShowsAndTakesTheDayInItsOwnTimeZone(identifier: String) async throws {
            let zone = try #require(TimeZone(identifier: identifier))
            let log = try LogFixture()
            let day = log.book.binding(to: \.day, of: log.tasting)
            let window = window(
                showing: LogDate(label: .logDate, day: day).environment(\.timeZone, zone)
            )
            defer { window.close() }
            try await wait { datePickers(in: window).count == 1 }
            let date = try #require(datePickers(in: window).first)
            #expect(date.timeZone == zone)
            #expect(Day(of: date.dateValue, in: zone) == log.tasting.day)
            try typeDate(into: date)
            try await wait { log.tasting.day == Self.typed }
        }

        // MARK: Stars

        /// VoiceOver has the five as one element. On iOS a press that the element does not
        /// answer becomes a tap on its middle, which would give three stars.
        @Test func theStarsAreTurnedUpAndDownAndAPressChangesNothing() async throws {
            let log = try LogFixture()
            let rating = log.book.binding(to: \.rating, of: log.tasting)
            let window = window(showing: RatingControl(rating: rating))
            defer { window.close() }
            // SwiftUI makes its elements once `SpokenElement` has asked for them.
            func spoken() -> SpokenElement? {
                SpokenElement.all().first { $0.identifier == "rating" }
            }
            try await wait { spoken() != nil }
            #expect(spoken()?.role == kAXStaticTextRole)
            let stars = try #require(element("rating", in: window))
            #expect(stars.accessibilityPerformPress?() == true)
            #expect(log.tasting.rating == .five)
            #expect(stars.accessibilityPerformDecrement?() == true)
            #expect(log.tasting.rating == .four)
            #expect(stars.accessibilityPerformIncrement?() == true)
            #expect(log.tasting.rating == .five)
        }

        // MARK: Working a window

        /// As VoiceOver finds it. SwiftUI's elements do what `NSAccessibilityProtocol` asks,
        /// and do not declare it.
        private func element(_ identifier: String, in object: AnyObject) -> AnyObject? {
            if object.accessibilityIdentifier?() == identifier { return object }
            let children = object.accessibilityChildren?() ?? []
            return children.lazy.compactMap { element(identifier, in: $0 as AnyObject) }.first
        }

        /// December 15, 2025, which `typeDate` types.
        private static let typed = Day(of: Date(timeIntervalSince1970: 1_765_800_000), in: .gmt)

        private func typeDate(into date: NSDatePicker) throws {
            let window = try #require(date.window)
            #expect(window.makeFirstResponder(date))
            let next = "\u{F703}"
            for key in ["1", "2", next, "1", "5", next, "2", "0", "2", "5", "\t"] {
                try press(key, in: window, code: key == next ? 124 : 7)
            }
        }

        /// Pauses in the typing that last until the test ends them.
        @MainActor
        private final class Pause {
            private(set) var begun = 0
            private var latest: AsyncStream<Void>.Continuation?

            var typing: TypingPause {
                TypingPause { [self] in
                    let (untilOver, latest) = AsyncStream.makeStream(of: Void.self)
                    self.latest = latest
                    begun += 1
                    // Over when it is ended, or when the task is cancelled.
                    for await _ in untilOver {}
                }
            }

            func end() { latest?.finish() }
        }

        private func window(
            showing screen: Screen?,
            of book: OpenBook,
            pause: Pause = Pause()
        ) -> NSWindow {
            book.screens = screen.map { [$0] } ?? []
            return window(
                showing: BookRoot(opener: BookOpener { book })
                    .environment(\.typingPause, pause.typing)
            )
        }

        private func window(showing content: some View) -> NSWindow {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 640, height: 1400),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: content)
            window.makeKeyAndOrderFront(nil)
            return window
        }

        private func editor(reading text: String, in window: NSWindow) async throws -> NSTextView {
            func found() -> NSTextView? {
                window.contentView?.all(NSTextView.self).first { $0.string == text }
            }
            try await wait { found() != nil }
            return try #require(found())
        }

        private func press(_ key: String, in window: NSWindow, code: UInt16 = 7) throws {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = NSEvent.keyEvent(
                    with: type,
                    location: .zero,
                    modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber,
                    context: nil,
                    characters: key,
                    charactersIgnoringModifiers: key,
                    isARepeat: false,
                    keyCode: code
                )
                try window.sendEvent(#require(event))
            }
        }

        private func datePickers(in window: NSWindow) -> [NSDatePicker] {
            window.contentView?.all(NSDatePicker.self) ?? []
        }
    }
#endif
