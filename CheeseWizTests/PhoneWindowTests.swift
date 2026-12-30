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

        /// An iPad would otherwise open the one book in two windows. An iPhone never does,
        /// so this reads what the app says of itself.
        @Test func thereIsOneWindow() {
            let scenes = Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest")
            let manifest = scenes as? [String: Any]
            #expect(manifest?["UIApplicationSupportsMultipleScenes"] as? Bool == false)
        }

        private func window(showing book: OpenBook) throws -> UIWindow {
            let scenes = UIApplication.shared.connectedScenes
            let window = try UIWindow(
                windowScene: #require(scenes.compactMap { $0 as? UIWindowScene }.first)
            )
            window.rootViewController = UIHostingController(
                rootView: BookRoot(opener: BookOpener { book })
            )
            window.makeKeyAndVisible()
            return window
        }

        /// The description is a text view too, and comes after.
        private func name(in window: UIWindow) -> UITextView? {
            window.all(UITextView.self).first
        }
    }
#endif
