#if os(iOS)
    import SwiftUI
    import Testing
    import UIKit

    @testable import CheeseWiz

    /// The app's own window content on an iPhone or iPad, for what a UI test cannot do.
    @MainActor
    struct PhoneWindowTests {
        /// A UI test types a line break as Return, and that ends the typing.
        @Test func aNamePastedWithLineBreaksIsShownOnOneLineAtOnce() async throws {
            let book = try TestOpenBook(cheeses: "Brie").book
            let window = try window(showing: book)
            defer { window.isHidden = true }
            try await wait { name(in: window) != nil }
            let field = try #require(name(in: window))
            // Without a keyboard: the page is laid out anew as that comes up, and it would
            // then show the right text even if nothing had put it right.
            field.selectedTextRange = field.textRange(
                from: field.endOfDocument,
                to: field.endOfDocument
            )
            field.paste(itemProviders: [NSItemProvider(object: " de\nMeaux\nfermier" as NSString)])
            try await wait { book.lastPage?.name == "Brie de Meaux fermier" }
            try await wait { field.text == "Brie de Meaux fermier" }
        }

        /// The page has less room above its first line than the cursor is given elsewhere.
        @Test func thePageStaysWhereItIsWhileItsFirstLineIsTyped() async throws {
            let book = try TestOpenBook(cheeses: "Brie").book
            let window = try window(showing: book)
            defer { window.isHidden = true }
            try await wait { name(in: window) != nil }
            let field = try #require(name(in: window))
            let page = try #require(window.all(UIScrollView.self).first)
            let start = page.contentOffset
            for typed in ["Briex", "Briexy", "Briexyz"] {
                field.insertText(String(typed.suffix(1)))
                try await wait { book.lastPage?.name == typed }
                // Time to move, which the page would do just after the letter.
                try await Task.sleep(for: .milliseconds(50))
                #expect(page.contentOffset == start)
            }
        }

        /// The Mac does not ask again, whatever the screen remembers, so this is not seen there.
        @Test func aRecipeWithNoNameTakesTheCursorOnceAndNotOnTheWayBackFromItsPhotos() async throws {
            let book = try TestOpenBook(cheeses: "Brie").book
            let recipe = try #require(book.change { try $0.addRecipe(kind: .dish) })
            book.open(.recipe(recipe))
            let window = try window(showing: book)
            defer { window.isHidden = true }
            func fields() -> [UITextView] { window.all(UITextView.self) }
            func fieldWithCursor() -> UITextView? { fields().first { $0.isFirstResponder } }
            try await wait { fieldWithCursor() != nil }

            // A space is no name. By the pause that saves it, the screen knows of the cursor.
            fieldWithCursor()?.insertText(" ")
            try await wait { recipe.name == " " && !book.hasUnsavedEdits }
            window.endEditing(true)

            book.open(.photosOfRecipe(recipe))
            try await wait { fields().isEmpty }
            // Until the move to the photos is over, the recipe does not count as left.
            try await Task.sleep(for: .milliseconds(500))
            book.screens.removeLast()
            try await wait { !fields().isEmpty }
            // Time to ask, which the screen would do as soon as it is there.
            try await Task.sleep(for: .milliseconds(200))
            #expect(fieldWithCursor() == nil)
        }

        /// An iPad would otherwise open the one book in two windows. An iPhone never does,
        /// so this reads what the app says of itself.
        @Test func thereIsOneWindow() {
            let scenes = Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest")
            let manifest = scenes as? [String: Any]
            #expect(manifest?["UIApplicationSupportsMultipleScenes"] as? Bool == false)
        }

        private func window(showing book: OpenBook) throws -> UIWindow {
            try .showing(BookRoot(opener: BookOpener { book }))
        }

        /// The description is a text view too, and comes after.
        private func name(in window: UIWindow) -> UITextView? {
            window.all(UITextView.self).first
        }
    }
#endif
