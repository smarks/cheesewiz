#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// The screens of the recipes in a window, with real events, and drawn to be looked at.
    @MainActor
    struct MacRecipeWindowTests {
        @Test(arguments: ["Ingredients of it", "Steps of it"])
        func aPauseSavesALongTextAndLeavesTheCursorInIt(text: String) async throws {
            let test = try TestOpenBook(cheeses: "Comté")
            let recipe = try #require(
                test.book.change { try $0.addRecipe(named: "Fondue", kind: .dish) }
            )
            recipe.changeIngredients(to: "Ingredients of it")
            recipe.changeSteps(to: "Steps of it")
            test.book.open(.recipe(recipe))
            let pause = Pause()
            let window = window(of: test.book, height: 1_100, pause: pause.typing)
            defer { window.close() }
            window.makeKeyAndOrderFront(nil)

            func found() -> NSTextView? {
                window.contentView?.all(NSTextView.self).first { $0.string == text }
            }
            try await wait { found() != nil }
            let editor = try #require(found())
            #expect(window.makeFirstResponder(editor))
            editor.setSelectedRange(NSRange(location: 0, length: 0))
            editor.insertText("x", replacementRange: editor.selectedRange())
            try await wait { pause.begun == 1 }
            #expect(test.book.hasUnsavedEdits)
            #expect([recipe.ingredients, recipe.steps].contains("x" + text))

            pause.end()
            try await wait { !test.book.hasUnsavedEdits }
            #expect(window.firstResponder === editor)
            #expect(editor.selectedRange() == NSRange(location: 1, length: 0))
            let reopened = try test.reopened()
            let saved = try #require(reopened.snapshot.recipes.first)
            #expect([saved.ingredients, saved.steps].contains("x" + text))
        }

        @Test func aRecipeWithNoNameTakesTheCursorAndIsSavedWhenTheFieldIsLeft() async throws {
            let test = try TestOpenBook(cheeses: "Comté")
            let recipe = try #require(test.book.change { try $0.addRecipe(kind: .dish) })
            test.book.open(.recipe(recipe))
            let pause = Pause()
            let window = window(of: test.book, height: 1_100, pause: pause.typing)
            defer { window.close() }
            window.makeKeyAndOrderFront(nil)
            func name() -> NSTextField? { window.contentView?.all(NSTextField.self).first }
            try await wait { name()?.currentEditor() != nil }

            // The pause does not end, so what saves is that the field is left.
            let editor = try #require(name()?.currentEditor() as? NSTextView)
            editor.insertText("F", replacementRange: editor.selectedRange())
            try await wait { pause.begun == 1 }
            #expect(test.book.hasUnsavedEdits)
            window.makeFirstResponder(nil)
            try await wait { !test.book.hasUnsavedEdits }
        }

        /// The Mac gives the keys to the first field it finds, with all that is in it
        /// selected, and the next key would replace the name.
        @Test func aRecipeThatOpensDoesNotGiveTheKeysToItsName() async throws {
            let test = try TestOpenBook(cheeses: "Comté")
            let recipe = try #require(
                test.book.change { try $0.addRecipe(named: "Fondue", kind: .dish) }
            )
            let window = window(of: test.book, height: 1_100, pause: TypingPause())
            defer { window.close() }
            window.makeKeyAndOrderFront(nil)
            // The name is the first field; the page of a cheese has one for its tags too.
            func name() -> String? {
                window.contentView?.all(NSTextField.self).first?.stringValue
            }
            try await wait { name() == "Comté" }
            let holder = window.firstResponder
            test.book.open(.recipe(recipe))
            try await wait { name() == "Fondue" }
            #expect(window.firstResponder === holder)
        }

        @Test func everyControlIsReadInWords() async throws {
            let book = try FixtureBook.recipes.open()
            let brie = try #require(book.snapshot.cheeses.first)
            let followed = try #require(book.snapshot.recipes(of: brie).first)
            book.open(.recipes(brie))
            let window = window(of: book, height: 1_100, pause: TypingPause())
            defer { window.close() }
            window.orderFront(nil)
            func element(_ identifier: String) -> SpokenElement? {
                SpokenElement.all().first { $0.identifier == identifier }
            }
            // Not the menus: their words are a title, which `SpokenElement` does not read.
            func unnamedButtons() -> [SpokenElement] {
                SpokenElement.all().filter {
                    $0.role == kAXButtonRole && $0.identifier != nil && ($0.label ?? "").isEmpty
                }
            }
            try await wait { element("recipe-tile") != nil }
            #expect(element("recipe-tile")?.label == followed.name)
            #expect(element("recipe-tile")?.value == "make")
            #expect(unnamedButtons().map(\.identifier) == [])

            book.open(.recipe(followed))
            try await wait { element("recipe-steps") != nil }
            #expect(element("recipe-name")?.label == "Name")
            #expect(element("recipe-ingredients")?.label == "Ingredients")
            #expect(element("recipe-steps")?.label == "Steps")
            #expect(element("choose-cheeses")?.label == "Choose cheeses")
            #expect(
                element("recipe-kind-reason")?.value
                    == "2 makes follow this recipe, so it cannot become a dish."
            )
            #expect(unnamedButtons().map(\.identifier) == [])
        }

        /// The images are kept in the test results. Each fails if it is nothing but paper.
        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
        func theScreensAreDrawn(in appearance: NSAppearance.Name) throws {
            let book = try FixtureBook.recipes.open()
            let comte = try #require(book.snapshot.cheeses.dropFirst().first)
            book.turn(to: comte)
            book.open(.recipes(comte))
            try draw(book, in: appearance, height: 700, named: "Mac recipes")
            let followed = try #require(
                book.snapshot.recipes.first { book.snapshot.cheeses(of: $0).count > 1 }
            )
            book.open(.recipe(followed))
            try draw(book, in: appearance, height: 1_250, named: "Mac recipe")
        }

        private func draw(
            _ book: OpenBook,
            in appearance: NSAppearance.Name,
            height: CGFloat,
            named name: String
        ) throws {
            let window = window(of: book, height: height, pause: TypingPause())
            defer { window.close() }
            window.appearance = NSAppearance(named: appearance)
            let view = try #require(window.contentView)
            view.layoutSubtreeIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let image = try #require(bitmap.representation(using: .png, properties: [:]))
            Attachment.record(image, named: "\(name) \(appearance.rawValue).png")
            let row = stride(from: 0, to: bitmap.pixelsHigh, by: 3)
            let colors = Set(row.compactMap { bitmap.colorAt(x: bitmap.pixelsWide / 6, y: $0) })
            #expect(colors.count > 3)
        }

        private func window(of book: OpenBook, height: CGFloat, pause: TypingPause) -> NSWindow {
            .showing(
                BookRoot(opener: BookOpener { book }).environment(\.typingPause, pause),
                height: height
            )
        }

        /// A pause in the typing that lasts until the test ends it.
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
    }
#endif
