#if os(macOS)
    import AppKit
    import CheeseWizCore
    import Testing

    @testable import CheeseWiz

    /// The search box in a window with its bar, worked with real key events.
    @MainActor
    struct SearchOnMacTests {
        /// The keys come one upon another, as they do from a hurried hand or while the app is
        /// busy.
        @Test func arrowKeysAndReturnTurnToARow() throws {
            let window = try window(showing: FixtureBook.cheeses.open())
            defer { window.close() }
            try window.search(for: "cow")
            try window.expect(["Brie de Meaux", "Comté"]) { window.words("search-result") }
            #expect(window.said.last == "Brie de Meaux")
            let saidBefore = window.said.count
            for key in [BookWindow.Key.downArrow, .upArrow, .downArrow, .return] {
                try window.press(key)
            }
            #expect(window.said.dropFirst(saidBefore) == ["Comté", "Brie de Meaux", "Comté"])
            try window.expect("Comté") { window.book.lastPage?.name }
            try window.expect(0) { window.rows.count }
            try window.expect("") { try window.box.stringValue }
        }

        @Test func eachPickIsSaidAndTheLastIsInSight() throws {
            let test = try TestOpenBook(cheeses: "Cheese 10")
            for number in 11..<40 { test.records.addCheese(named: "Cheese \(number)") }
            try test.records.save()
            let window = try window(showing: test.reopened())
            defer { window.close() }
            try window.search(for: "chees")
            try window.expect(true) { window.hasRowInSight(named: "Cheese 10") }
            #expect(!window.hasRowInSight(named: "Cheese 39"))
            // SwiftUI tells a view of one change in a frame, and there are several keys in one.
            let saidBefore = window.said.count
            for _ in 11..<40 { try window.press(.downArrow) }
            let names = (11..<40).map { "Cheese \($0)" }
            #expect(Array(window.said.dropFirst(saidBefore)) == names)
            try window.expect(true) { window.hasRowInSight(named: "Cheese 39") }
            #expect(!window.hasRowInSight(named: "Cheese 10"))
            // Another letter finds as many rows and picks the first again.
            try window.search(for: "e")
            try window.expect(true) { window.hasRowInSight(named: "Cheese 10") }
        }

        @Test func escapeEndsTheSearchAndLeavesThePage() throws {
            let window = try window(showing: FixtureBook.cheeses.open())
            defer { window.close() }
            try window.search(for: "roquefort")
            try window.expect(1) { window.rows.count }
            try window.press(.escape)
            try window.expect(0) { window.rows.count }
            try window.expect("") { try window.box.stringValue }
            #expect(window.book.lastPage?.name == "Brie de Meaux")
        }

        @Test func whatIsPickedAndThatNothingIsFoundAreSaid() throws {
            let window = try window(showing: FixtureBook.cheeses.open())
            defer { window.close() }
            try window.search(for: "cow")
            try window.expect(2) { window.rows.count }
            try window.press(.downArrow)
            try window.expect("Comté") { window.said.last }
            try window.search(for: "x")
            let words = "Nothing in the book matches “cowx”."
            try window.expect(words) { window.said.last }
            #expect(window.words("search-nothing") == [words])
            #expect(window.rows.isEmpty)
        }

        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
        func theRowsAreDrawnOverThePage(in appearance: NSAppearance.Name) throws {
            let window = try window(showing: FixtureBook.cheeses.open())
            defer { window.close() }
            window.window.appearance = NSAppearance(named: appearance)
            try window.search(for: "co")
            try window.expect(true) { window.rows.count > 1 }
            try window.keepPicture(named: "Mac search \(appearance.rawValue)")
        }

        private func window(showing book: OpenBook) -> BookWindow {
            BookWindow(showing: book, width: 760, height: 700)
        }
    }

    extension BookWindow {
        /// Types into the box, after what is in it.
        fileprivate func search(for text: String) throws {
            try expect(true) { (try? box) != nil }
            let box = try box
            if box.currentEditor() == nil { window.makeFirstResponder(box) }
            for letter in text { try press(String(letter), keyCode: 7) }
        }

        /// The one field outside the content of the window. The window's title, which is there
        /// too, cannot be typed in.
        fileprivate var box: NSTextField {
            get throws {
                let content = try #require(window.contentView)
                return try #require(
                    fields(in: content.superview).first {
                        $0.isEditable && !$0.isDescendant(of: content)
                    }
                )
            }
        }

        private func fields(in view: NSView?) -> [NSTextField] {
            guard let view else { return [] }
            return ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap(fields)
        }

        fileprivate var rows: [SpokenElement] { elements("search-result") }

        fileprivate func hasRowInSight(named name: String) -> Bool {
            rows.contains { $0.label == name && hasInSight($0) }
        }
    }
#endif
