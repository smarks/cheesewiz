#if os(macOS)
    import AppKit
    import CheeseWizCore
    import SQLite3
    import Testing

    @testable import CheeseWiz

    /// Contents and Deleted in a window, read as VoiceOver reads them.
    @MainActor
    struct ContentsOnMacTests {
        /// Every way to arrange Contents, one after the other in one window that has room for
        /// all of it.
        @Test func everyArrangementShowsWhatTheCoreGivesInItsOrder() throws {
            let book = try FixtureBook.cheeses.open()
            book.openContents()
            let window = BookWindow(showing: book, height: 1600)
            defer { window.close() }
            for grouping in ContentsGrouping.all(of: book.kinds) {
                for filter in ContentsFilter.allCases {
                    book.contents = ContentsArrangement(grouping: grouping, filter: filter)
                    let groups = try book.snapshot.contents(groupedBy: grouping, showing: filter)
                    let expected = groups.flatMap { group in
                        [grouping.title(of: group.heading)] + group.rows.map(\.cheese.name)
                    }
                    try window.expect(expected + ["Recipes"]) {
                        window.words("contents-heading", "contents-entry")
                    }
                }
            }
        }

        @Test func anEntrySaysItsRegionsItsRatingAndItsMarks() throws {
            let book = try FixtureBook.cheeses.open()
            let edam = try #require(book.change { $0.addCheese(named: "Edam") })
            book.change { try $0.addTasting(to: edam) }
            book.turn(to: book.snapshot.cheeses[1])
            book.openContents()
            let window = BookWindow(showing: book, height: 1600)
            defer { window.close() }
            let expected = [
                "Brie de Meaux: Île-de-France; Rated 5 out of 5",
                "Comté: Jura, France; Rated 4 out of 5; made; the page you came from",
                "Edam: tasted, not rated",
                "Mozzarella di Bufala Campana: Campania; Lazio; Puglia; Rated 4.5 out of 5; made",
                "Roquefort: Occitanie; not tasted",
                "Alpine tomme: make; Comté",
                "Caprese: dish; Mozzarella di Bufala Campana",
                "Fondue: dish; Comté",
                "Gougères: dish; Comté",
            ]
            try window.expect(expected) {
                (window.elements("contents-entry") + window.elements("contents-recipe"))
                    .map { "\($0.label ?? ""): \($0.value ?? "")" }
            }
        }

        /// The value's heading is far down, past what the window has room for.
        @Test func contentsOpenedAtAValueIsScrolledToIt() throws {
            let book = try TestOpenBook(starterFile: .init()).book
            let milk = try #require(book.kinds.kind(forKey: "milk"))
            let window = BookWindow(showing: book, height: 500)
            defer { window.close() }
            let last = try #require(
                book.snapshot.contents(groupedBy: .kind(milk), showing: .all).compactMap {
                    if case .value(let value) = $0.heading { value } else { nil }
                }.last
            )
            book.openContents(at: last)
            try window.expect(true) { window.words("contents-heading").contains(last.name) }
            #expect(book.headingToOpenAt == nil)
        }

        @Test func aRecipeChosenInContentsOpens() throws {
            let book = try FixtureBook.cheeses.open()
            let recipe = try #require(book.snapshot.recipes.first)
            book.openContents()
            let window = BookWindow(showing: book, height: 1600)
            defer { window.close() }
            try window.expect(recipe.name) { window.words("contents-recipe").first }
            try window.click(window.elements("contents-recipe").first)
            try window.expect([.recipe(recipe)]) { book.screens }
        }

        /// Of the four cheeses three are tasted, and one of those has three regions.
        @Test func theHeaderSaysHowManyCheesesAreShown() throws {
            let book = try FixtureBook.cheeses.open()
            book.openContents()
            let region = try #require(book.kinds.kind(forKey: "region"))
            book.contents = ContentsArrangement(grouping: .kind(region), filter: .tasted)
            let window = BookWindow(showing: book, height: 1600)
            defer { window.close() }
            try window.expect(5) { window.elements("contents-entry").count }
            #expect(window.words("contents-count", "contents-none") == ["Showing 3 of 4"])

            for cheese in book.snapshot.cheeses { book.change { try $0.addTasting(to: cheese) } }
            book.contents.filter = .notYetTried
            try window.expect(["Showing 0 of 4", "Every cheese has been tasted or made."]) {
                window.words("contents-count", "contents-none")
            }
        }

        /// The heading is over all of them.
        @Test(arguments: [(640, 1), (1024, 2), (1376, 3)])
        func theEntriesStandInAsManyColumnsAsTheWidthHasRoomFor(
            width: CGFloat, columnCount: Int
        ) throws {
            let test = try TestOpenBook()
            let names = (1...6).map { "Brie \($0)" }
            for name in names { test.records.addCheese(named: name) }
            try test.records.save()
            let book = try test.reopened()
            book.openContents()
            let window = BookWindow(showing: book, width: width)
            defer { window.close() }
            try window.expect(names) { window.words("contents-entry") }
            let frames = window.elements("contents-entry").map(\.frame)
            #expect(Set(frames.map { $0.minX.rounded() }).count == columnCount)
            // Down the first column and then down the next.
            let length = names.count / columnCount
            #expect(Set(frames.prefix(length).map { $0.minX.rounded() }).count == 1)
            let heading = try #require(window.elements("contents-heading").first).frame
            #expect(heading.maxX >= frames.map(\.maxX).max() ?? .infinity)
        }

        /// Hundreds of cheeses can stand under one heading.
        @Test(arguments: [640, 1376])
        func onlyTheEntriesInSightAreMade(width: CGFloat) throws {
            let test = try TestOpenBook()
            for number in 100..<700 { test.records.addCheese(named: "Cheese \(number)") }
            try test.records.save()
            let book = try test.reopened()
            book.openContents()
            let window = BookWindow(showing: book, width: width, height: 700)
            defer { window.close() }
            try window.expect(true) { window.words("contents-entry").contains("Cheese 100") }
            // One of three columns made whole would have 200 by itself.
            #expect(window.elements("contents-entry").count < 200)
        }

        /// The bar is no part of what scrolls. The heading asked for is at the foot.
        @Test func theBarStaysWhereItIsWhileTheListScrolls() throws {
            let book = try TestOpenBook(starterFile: .init()).book
            let window = BookWindow(showing: book, height: 500)
            defer { window.close() }
            book.openContents()
            let bar = ["page-title", "search-field", "contents-group-by", "contents-show"]
            func places() -> [CGRect] { bar.flatMap { window.elements($0) }.map(\.frame) }
            try window.expect(true) {
                places().count == bar.count && !window.words("contents-entry").isEmpty
            }
            let before = places()
            let last = try #require(book.contentsListing.get().groups.last?.heading)
            book.headingToOpenAt = last
            try window.expect(true) {
                window.words("contents-heading").contains(book.contents.grouping.title(of: last))
            }
            #expect(places() == before)
        }

        // MARK: Search

        @Test func theListIsNarrowedAsTheReaderTypesAndTheSearchOutlastsAPage() throws {
            let book = try FixtureBook.cheeses.open()
            book.openContents()
            let window = BookWindow(showing: book)
            defer { window.close() }
            try window.expect(4) { window.elements("contents-entry").count }
            let field = window.fields(in: window.window.contentView).first { $0.isEditable }
            try window.type("comte", into: #require(field))
            try window.expect(["Comté"]) { window.words("contents-entry") }
            #expect(window.words("contents-recipe") == [])
            #expect(window.words("contents-count") == ["1 of 4 cheeses matches “comte”"])

            try window.click(window.elements("contents-entry").first)
            try window.expect("Comté") { book.lastPage?.name }
            book.openContents()
            try window.expect(["Comté"]) { window.words("contents-entry") }
            #expect(window.elements("search-field").first?.value == "comte")
            try window.click(window.elements("clear-search").first)
            try window.expect(4) { window.elements("contents-entry").count }
            #expect(window.words("contents-count") == ["4 cheeses"])
            #expect(window.words("clear-search") == [])
        }

        /// In the place of the list, and VoiceOver is told.
        @Test func nothingFoundIsSaidWithTheWaysOutOfIt() throws {
            let book = try FixtureBook.cheeses.open()
            book.contents = ContentsArrangement(filter: .tasted, query: "roquefort")
            book.openContents()
            let window = BookWindow(showing: book)
            defer { window.close() }
            let words = "No tasted cheese matches “roquefort”. One cheese that is not tasted does."
            try window.expect([words]) { window.words("contents-nothing") }
            #expect(window.said.last == words)
            #expect(window.words("contents-count", "contents-entry", "contents-recipe") == [])
            try window.click(window.elements("show-all-cheeses").first)
            try window.expect(["Roquefort"]) { window.words("contents-entry") }
            #expect(book.contents.query == "roquefort")

            book.contents.query = "wensleydale"
            let nothing = "Nothing in the book matches “wensleydale”."
            try window.expect([nothing]) { window.words("contents-nothing") }
            #expect(window.said.last == nothing)
            #expect(window.words("show-all-cheeses") == [])
            // On the map it is the same.
            book.contents.layout = .atlas
            try window.expect(0) { window.elements("contents-group-by").count }
            #expect(window.words("contents-nothing") == [nothing])
            let ofTheMap = String(localized: .atlasEmpty)
            #expect(!window.elements.contains { $0.value == ofTheMap })
            try window.click(window.elements("clear-search").first)
            try window.expect(["4 cheeses"]) { window.words("contents-count") }
        }

        /// The question that deletes a page has just promised Deleted at the foot of Contents.
        @Test func deletedIsAtTheFootOfTheAtlasAndOfAnEmptiedBook() throws {
            let book = try TestOpenBook(cheeses: "Brie").book
            book.change { try $0.addRecipe(named: "Fondue", kind: .dish) }
            book.contents.layout = .atlas
            book.openContents()
            let window = BookWindow(showing: book)
            defer { window.close() }
            try window.expect(["Deleted · 0"]) { window.words("deleted-button") }
            try window.expect(true) {
                window.elements("deleted-button").allSatisfy(window.hasInSight)
            }
            #expect(window.saysNothingIsDeleted)
            #expect(window.words("contents-recipe") == [])

            try book.delete(#require(book.snapshot.cheeses.first))
            try window.expect(["Fondue", "Deleted · 1"]) {
                window.words("contents-recipe", "deleted-button")
            }
            #expect(!window.saysNothingIsDeleted)
            try window.click(window.elements("deleted-button").first)
            try window.expect(["Restore, Brie"]) { window.words("restore") }
            try window.click(window.elements("restore").first)
            try window.expect(true) { window.saysNothingIsDeleted }
            book.screens = []
            // The Atlas again, as the reader had left it.
            try window.expect(["Deleted · 0"]) {
                window.words("contents-recipe", "deleted-button")
            }
        }

        /// As when the disk fails: the store loses its tastings while the book is open.
        @Test func contentsThatCannotBeReadSaysSoAboveItsFoot() throws {
            let folder = URL.temporaryDirectory.appending(path: "CheeseWizTests-\(UUID())")
            defer { #expect(throws: Never.self) { try FileManager.default.removeItem(at: folder) } }
            let container = try OpenBook.container(in: folder)
            let records = Book(container: container)
            records.addCheese(named: "Brie")
            try records.save()
            let book = try OpenBook(
                container: container,
                lastPageRead: LastPageRead(defaults: TestOpenBook.emptyDefaults())
            )
            var store: OpaquePointer?
            let path = try #require(container.configurations.first).url.path(percentEncoded: false)
            #expect(sqlite3_open(path, &store) == SQLITE_OK)
            #expect(sqlite3_exec(store, "DROP TABLE ZTASTING", nil, nil, nil) == SQLITE_OK)
            #expect(sqlite3_close(store) == SQLITE_OK)

            book.openContents()
            let window = BookWindow(showing: book)
            defer { window.close() }
            try window.expect(1) { window.elements("trouble").count }
            #expect(window.words("deleted-button") == ["Deleted · 0"])
            #expect(window.elements("contents-group-by").count == 1)
            book.contents.layout = .atlas
            // Only the list can be grouped.
            try window.expect(0) { window.elements("contents-group-by").count }
            #expect(window.elements("trouble").count == 1)
            #expect(window.words("deleted-button") == ["Deleted · 0"])
        }

        // MARK: Deleted

        /// The rows below move up as soon as a page is restored, and bring the next button
        /// under the pointer.
        @Test func aDoubleClickRestoresOnePage() throws {
            let book = try TestOpenBook(cheeses: "Brie", "Comté", "Edam", "Feta").book
            for _ in 0..<3 { try book.delete(#require(book.lastPage)) }
            book.open(.deleted)
            let window = BookWindow(showing: book)
            defer { window.close() }
            try window.expect(3) { window.elements("restore").count }
            let restore = window.elements("restore").first
            try window.click(restore)
            try window.expect(2) { window.elements("restore").count }
            try window.click(restore, count: 2)
            // The last button is where it was only if the second click restored nothing.
            try window.click(window.elements("restore").last)
            try window.expect(["Comté"]) { book.reading.deletedPages.map(\.name) }
        }

        // MARK: Pictures, kept in the test results

        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
        func contentsIsDrawn(in appearance: NSAppearance.Name) throws {
            let book = try FixtureBook.cheeses.open()
            book.turnPage(.next)
            book.openContents()
            let category = try #require(book.kinds.kind(forKey: "category"))
            book.contents.grouping = .kind(category)
            let window = BookWindow(showing: book)
            defer { window.close() }
            window.window.appearance = NSAppearance(named: appearance)
            try window.expect(5) { window.elements("contents-entry").count }
            try window.keepPicture(named: "Mac Contents \(appearance.rawValue)")
        }

        @Test func theAtlasIsDrawn() throws {
            let book = try TestOpenBook(starterFile: .init()).book
            book.contents.layout = .atlas
            book.openContents()
            let window = BookWindow(showing: book)
            defer { window.close() }
            try window.expect(1) { window.elements("deleted-button").count }
            try window.keepPicture(named: "Mac Atlas")
        }

        @Test func deletedIsDrawnWithTheWordsOnItsButtonsInTheirNames() throws {
            let book = try FixtureBook.cheeses.open()
            for _ in 0..<2 { try book.delete(#require(book.lastPage)) }
            let recipe = try #require(book.snapshot.recipes.first)
            let names = ["Brie de Meaux", "Comté", recipe.name]
            book.change { try $0.delete(recipe) }
            book.openContents()
            book.open(.deleted)
            let window = BookWindow(showing: book)
            defer { window.close() }
            try window.expect(names) { window.words("deleted-page") }
            #expect(window.words("contents-heading") == ["Cheeses", "Recipes"])
            // Voice Control presses a button by the words on it.
            #expect(window.words("restore") == names.map { "Restore, \($0)" })
            #expect(window.words("destroy") == names.map { "Delete permanently…, \($0)" })
            try window.keepPicture(named: "Mac Deleted")
        }
    }

    extension BookWindow {
        fileprivate var saysNothingIsDeleted: Bool {
            elements.contains { $0.value == "Nothing is in Deleted." }
        }
    }
#endif
