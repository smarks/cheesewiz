#if os(iOS)
    import SwiftUI
    import Testing
    import UIKit

    @testable import CheeseWiz

    /// The app's own window content on an iPhone or iPad, for what a UI test cannot do.
    @MainActor
    struct PhoneWindowTests {
        private let pencil = Pencil()

        /// A UI test types a line break as Return, and that ends the typing.
        @Test func aNamePastedWithLineBreaksIsShownOnOneLineAtOnce() async throws {
            let book = try TestOpenBook(cheeses: "Brie").book
            let window = try window(showing: book)
            defer { window.isHidden = true }
            let field = try await pencil.open(CheesePageField.name, in: window)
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
            let field = try await pencil.open(CheesePageField.name, in: window)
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
            func fieldWithCursor() -> UITextView? {
                window.all(UITextView.self).first { $0.isFirstResponder }
            }
            func screenCount() -> Int? {
                let bar = window.all(UINavigationBar.self).first
                return (bar?.delegate as? UINavigationController)?.viewControllers.count
            }
            try await wait { fieldWithCursor() != nil }

            // A space is no name. By the pause that saves it, the screen knows of the cursor.
            fieldWithCursor()?.insertText(" ")
            try await wait { recipe.name == " " && !book.hasUnsavedEdits }
            window.endEditing(true)

            book.open(.photosOfRecipe(recipe))
            try await wait { screenCount() == 3 }
            // Until the move to the photos is over, the recipe does not count as left.
            try await Task.sleep(for: .milliseconds(500))
            book.screens.removeLast()
            try await wait { screenCount() == 2 }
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
            try .showing(WithPencil(pencil: pencil, root: BookRoot(opener: BookOpener { book })))
        }
    }
#endif
