#if os(iOS)
    import CheeseWizCore
    import SwiftUI
    import Testing
    import UIKit

    @testable import CheeseWiz

    /// The tags field in a window of an iPhone or iPad, for what a UI test cannot do.
    @MainActor
    struct PhoneTagTests {
        private let book: OpenBook
        private let cheese: Cheese
        private let tag: AttributeKind

        init() throws {
            book = try TestOpenBook(cheeses: "Brie").book
            cheese = try #require(book.lastPage)
            tag = try #require(book.kinds.kind(forKey: "tag"))
        }

        private var tags: [String] { book.snapshot.values(tickedOn: cheese).map(\.name) }

        /// The last of the fields on the page, after the name and the description. A narrow
        /// page has it once there is a text in it.
        private func tagField(in window: UIWindow) -> UITextView? {
            window.all(UITextView.self).dropFirst(2).first
        }

        // MARK: Leaving the app

        @Observable
        final class Phase {
            var scene = ScenePhase.active
        }

        private struct BookInPhase: View {
            let book: OpenBook
            let phase: Phase

            var body: some View {
                BookRoot(opener: BookOpener { book }).environment(\.scenePhase, phase.scene)
            }
        }

        /// As when a call comes in, or the notifications are pulled down for a look.
        @Test func halfATagStaysWhileTheAppIsInactiveAndIsKeptInTheBackground() async throws {
            let phase = Phase()
            let window = try UIWindow.showing(BookInPhase(book: book, phase: phase))
            defer { window.isHidden = true }
            try await wait { !window.all(UITextView.self).isEmpty }
            book.typeTag("gi", ofKind: tag, on: cheese)
            // Saved as the app goes inactive, which shows that the page has seen it.
            book.changeAbout(cheese, to: "Soft")
            phase.scene = .inactive
            try await wait { !book.hasUnsavedEdits }
            #expect(book.typedTag?.text == "gi")
            #expect(tags.isEmpty)

            phase.scene = .background
            try await wait { tags == ["gi"] }
            #expect(book.typedTag == nil)
        }

        // MARK: On a small phone

        @Observable
        final class Width {
            var sizeClass = UserInterfaceSizeClass.compact
        }

        private struct BookOfWidth: View {
            let book: OpenBook
            let width: Width

            var body: some View {
                BookRoot(opener: BookOpener { book })
                    .environment(\.horizontalSizeClass, width.sizeClass)
            }
        }

        /// A new name, once it shows, shows that the page has done with all that came before.
        private func waitUntilThePageHasCaughtUp(in window: UIWindow) async throws {
            book.rename(cheese, to: "Brie de Meaux")
            try await wait { window.all(UITextView.self).first?.text == "Brie de Meaux" }
        }

        /// A page as long as the screen cannot be scrolled far enough before the keyboard is
        /// up, and no letter is typed after that.
        @Test func theFieldGoesToTheTopWhenTheKeyboardComesAfterTheLastLetter() async throws {
            let window = try UIWindow.showing(
                BookOfWidth(book: book, width: Width()),
                size: CGSize(width: 375, height: 700)
            )
            defer { window.isHidden = true }
            try await wait { !window.all(UITextView.self).isEmpty }
            book.typeTag("g", ofKind: tag, on: cheese)
            try await wait { tagField(in: window)?.text == "g" }
            let field = try #require(tagField(in: window))
            let page = try #require(window.all(UIScrollView.self).first)
            /// From the bar down to the field, in which there is only the field's outline.
            func room() -> CGFloat {
                field.convert(field.bounds, to: window).minY - page.adjustedContentInset.top
            }
            field.becomeFirstResponder()
            field.insertText("i")
            try await wait { book.typedTag?.text == "gi" }
            try await waitUntilThePageHasCaughtUp(in: window)
            #expect(room() > 30)

            window.rootViewController?.additionalSafeAreaInsets.bottom = 400
            try await wait { (0...30).contains(room()) }
        }

        /// As when a large iPhone is turned: the field is another one, elsewhere on the page.
        @Test func halfATagMovesToTheFieldOfAWiderPageAndBack() async throws {
            let width = Width()
            let window = try UIWindow.showing(BookOfWidth(book: book, width: width))
            defer { window.isHidden = true }
            try await wait { !window.all(UITextView.self).isEmpty }
            book.typeTag("g", ofKind: tag, on: cheese)
            try await wait { tagField(in: window)?.text == "g" }
            var field = try #require(tagField(in: window))
            field.becomeFirstResponder()
            field.insertText("i")
            try await wait { book.typedTag?.text == "gi" }

            for sizeClass in [UserInterfaceSizeClass.regular, .compact] {
                width.sizeClass = sizeClass
                try await wait {
                    let shown = tagField(in: window)
                    return window.all(UITextView.self).count == 3 && shown !== field
                        && shown?.text == "gi"
                }
                field = try #require(tagField(in: window))
                try await waitUntilThePageHasCaughtUp(in: window)
                #expect(book.typedTag?.text == "gi")
                #expect(tags.isEmpty)
            }
            window.all(UITextView.self)[1].becomeFirstResponder()
            try await wait { tags == ["gi"] }
        }

        /// The tag is made as the cursor goes, and the page must not go back to the field it
        /// left empty.
        @Test func theDescriptionTappedWithATagHalfTypedStaysInSight() async throws {
            let window = try UIWindow.showing(
                BookRoot(opener: BookOpener { book }).environment(\.horizontalSizeClass, .compact),
                size: CGSize(width: 375, height: 560)
            )
            defer { window.isHidden = true }
            try await wait { window.all(UITextView.self).count == 2 }
            let page = try #require(window.all(UIScrollView.self).first)
            let description = try #require(window.all(UITextView.self).last)
            /// How far below the bar the description begins.
            func room() -> CGFloat {
                description.convert(description.bounds, to: window).minY
                    - page.adjustedContentInset.top
            }
            func isInSight() -> Bool { room() >= 0 }

            book.typeTag("late", ofKind: tag, on: cheese)
            try await wait { tagField(in: window)?.text == "late" }
            let field = try #require(tagField(in: window))
            // Saved as the field takes the cursor, which shows that the page has seen it.
            book.changeAbout(cheese, to: "Soft")
            field.becomeFirstResponder()
            try await wait { !book.hasUnsavedEdits && !isInSight() }

            // Put just under the bar, again if the page has yet to go to the field.
            var looks = 0
            try await wait {
                looks = isInSight() ? looks + 1 : 0
                if !isInSight() { page.contentOffset.y += room() - 10 }
                return looks == 10
            }
            description.becomeFirstResponder()
            try await wait { tags == ["late"] && field.text?.isEmpty != false }
            try await waitUntilThePageHasCaughtUp(in: window)
            #expect(isInSight())
        }

        // MARK: Return

        /// A field of one line would let go of the cursor, and the keyboard would go with it.
        @Test func theCursorStaysInTheFieldFromOneTagToTheNext() async throws {
            let window = try UIWindow.showing(BookOfWidth(book: book, width: Width()))
            defer { window.isHidden = true }
            try await wait { !window.all(UITextView.self).isEmpty }
            book.typeTag("g", ofKind: tag, on: cheese)
            try await wait { tagField(in: window)?.text == "g" }
            let field = try #require(tagField(in: window))
            field.becomeFirstResponder()
            for letter in "ift\nlate\nsoft" {
                field.insertText(String(letter))
                #expect(field.isFirstResponder)
            }
            try await wait { tags == ["gift", "late"] && field.text == "soft" }
            #expect(field.isFirstResponder)

            field.insertText("\n")
            try await wait { tags == ["gift", "late", "soft"] && field.text.isEmpty }
            #expect(field.isFirstResponder)
            field.insertText("\n")
            try await wait { !field.isFirstResponder && field.text.isEmpty }
        }

        /// The field still has the space that follows a comma.
        @Test func returnAfterACommaAndASpaceEndsTheTyping() async throws {
            let window = try UIWindow.showing(BookOfWidth(book: book, width: Width()))
            defer { window.isHidden = true }
            try await wait { !window.all(UITextView.self).isEmpty }
            book.typeTag("g", ofKind: tag, on: cheese)
            try await wait { tagField(in: window)?.text == "g" }
            let field = try #require(tagField(in: window))
            field.becomeFirstResponder()
            for letter in "ift, " { field.insertText(String(letter)) }
            try await wait { tags == ["gift"] && field.text == " " }
            #expect(field.isFirstResponder)
            field.insertText("\n")
            try await wait { !field.isFirstResponder && field.text.isEmpty }
            #expect(tags == ["gift"])
        }

        // MARK: Input methods

        /// Its comma is one of the letters yet to be made into others, and its arrows, on a
        /// keyboard with keys, pick a word.
        @Test func anInputMethodAtWorkIsLeftToIt() async throws {
            let window = try UIWindow.showing(
                BookRoot(opener: BookOpener { book }).environment(\.horizontalSizeClass, .regular)
            )
            defer { window.isHidden = true }
            try await wait { tagField(in: window) != nil }
            let field = try #require(tagField(in: window))
            field.becomeFirstResponder()
            #expect(!InputMethod.isComposing)
            field.setMarkedText("ふゆ、", selectedRange: NSRange(location: 3, length: 0))
            #expect(InputMethod.isComposing)
            try await wait { book.typedTag?.text == "ふゆ、" || !tags.isEmpty }
            try await waitUntilThePageHasCaughtUp(in: window)
            #expect(tags.isEmpty)
            #expect(field.text == "ふゆ、")

            field.unmarkText()
            #expect(!InputMethod.isComposing)
            field.insertText("、g")
            try await wait { tags == ["ふゆ"] && book.typedTag?.text == "g" }
        }
    }
#endif
