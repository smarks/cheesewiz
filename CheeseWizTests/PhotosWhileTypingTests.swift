#if os(iOS)
    import CheeseWizCore
    import SwiftUI
    import Testing
    import UIKit

    @testable import CheeseWiz

    /// Photos that come while the cursor is in a field, on every screen that has both. The
    /// photo shows, and the typing goes on as if none had come, on the same spot.
    @MainActor
    @Suite(.serialized)
    struct PhotosWhileTypingTests {
        enum TypedText: CaseIterable {
            case name
            case description
            case recipe
            case tasting
            case journalNote
            case caption
        }

        /// A record with a text that reads "Firm", and the screen it is typed on.
        private struct Typing {
            let owner: PhotoOwner
            let text: () -> String
            let field: AnyHashable
            let screen: AnyView
        }

        @Test(arguments: TypedText.allCases)
        func aPhotoShowsAndLeavesTheTypingAlone(in typed: TypedText) async throws {
            let test = try TestOpenBook(cheeses: "Brie", "Comté")
            let book = test.book
            let typing = try typing(typed, in: test)
            let pencil = Pencil()
            let window = try UIWindow.showing(WithPencil(pencil: pencil, root: typing.screen))
            defer { window.isHidden = true }
            let editor = try await pencil.open(typing.field, in: window)
            #expect(editor.text == "Firm")
            editor.selectedRange = NSRange(location: 2, length: 0)
            let photo = try ChosenPhoto(#require(FixturePhotos.files().first))
            /// How far down the screen the cursor is, once the page and the keyboard stand still.
            func heightOfCursor() async throws -> CGFloat {
                var (last, sameLooks) = (CGFloat.nan, 0)
                try await wait {
                    let cursor = try #require(editor.selectedTextRange).end
                    let top = editor.convert(editor.caretRect(for: cursor), to: nil).minY
                    sameLooks = top == last ? sameLooks + 1 : 0
                    last = top
                    return sameLooks == 20
                }
                return last
            }

            func expectTyping(
                at location: Int, of text: String, height: CGFloat
            ) async throws {
                let distance = try await heightOfCursor() - height
                #expect(abs(distance) < 1, "the page moved")
                #expect(editor.window != nil && editor.isFirstResponder)
                #expect(editor.text == text)
                #expect(editor.selectedRange == NSRange(location: location, length: 0))
                #expect(typing.text() == text)
            }

            // After a pause, which has saved the letter.
            editor.insertText("x")
            try await wait { typing.text() == "Fixrm" && !book.hasUnsavedEdits }
            let height = try await heightOfCursor()
            // The screens show a photo once the book is read again with it.
            let first = book.reading
            await book.photoImports.add([photo], to: typing.owner, in: book).value
            let second = book.reading
            #expect(second !== first)
            try await expectTyping(at: 3, of: "Fixrm", height: height)

            // Between two letters.
            editor.insertText("y")
            await book.photoImports.add([photo], to: typing.owner, in: book).value
            editor.insertText("z")
            try await wait { book.reading !== second }
            try await expectTyping(at: 5, of: "Fixyzrm", height: height)
        }

        private func typing(_ typed: TypedText, in test: TestOpenBook) throws -> Typing {
            let book = test.book
            let brie = try #require(book.lastPage)
            let root = AnyView(BookRoot(opener: BookOpener { book }))
            switch typed {
            case .name:
                book.change { _ in brie.rename(to: "Firm") }
                return Typing(
                    owner: .cheese(brie), text: { brie.name }, field: CheesePageField.name,
                    screen: root
                )
            case .description:
                book.change { _ in brie.changeAbout(to: "Firm") }
                return Typing(
                    owner: .cheese(brie), text: { brie.about },
                    field: CheesePageField.description, screen: root
                )
            case .recipe:
                let recipe = try #require(book.change { try $0.addRecipe(kind: .dish) })
                book.change { _ in
                    recipe.rename(to: "Tart")
                    recipe.changeIngredients(to: "Firm")
                }
                book.open(.recipe(recipe))
                return Typing(
                    owner: .recipe(recipe), text: { recipe.ingredients },
                    field: RecipeField.ingredients, screen: root
                )
            case .tasting:
                let tasting = try #require(book.change { try $0.addTasting(to: brie) })
                book.change { _ in tasting.notes = "Firm" }
                book.open(.tastings(brie))
                return Typing(
                    owner: .tasting(tasting), text: { tasting.notes },
                    field: LogField.tastingNotes(tasting.recordIdentifier), screen: root
                )
            case .journalNote:
                let batch = try #require(book.change { try $0.addBatch(to: brie) })
                let entry = try #require(book.change { try $0.addJournalEntry(to: batch) })
                book.change { _ in entry.text = "Firm" }
                book.open(.batch(batch))
                return Typing(
                    owner: .journalEntry(entry), text: { entry.text },
                    field: LogField.journalText(entry.recordIdentifier), screen: root
                )
            case .caption:
                let photos = try test.addPhotos(
                    "Firm", to: .cheese(brie), picture: .made(width: 400, height: 300)
                )
                let page = ViewerPage(
                    book: book, cheese: brie, opened: PhotoViewing(photos[0], among: photos)
                )
                return Typing(
                    owner: .cheese(brie), text: { photos[0].caption },
                    field: PhotoField.caption, screen: AnyView(page)
                )
            }
        }
    }
#endif
