#if os(macOS)
    import CheeseWizCore
    import SwiftUI
    import Testing

    @testable import CheeseWiz

    /// Home in a window, read as VoiceOver reads it.
    @MainActor
    struct HomeOnMacTests {
        private let rated = [
            "Brie de Meaux", "Parmigiano Reggiano", "Comté", "Humboldt Fog", "Gruyère",
            "Roquefort", "Tomme de Savoie", "Manchego", "Cheddar", "Époisses", "Stilton",
            "Gouda", "Morbier", "Mozzarella di Bufala Campana", "Havarti", "Limburger",
        ]

        /// Down the first column and then down the second, whatever the width.
        @Test(arguments: [(640, 1), (1000, 2), (1376, 3)])
        func thePartsStandWhereTheWidthHasRoomForThem(width: CGFloat, columnCount: Int) throws {
            let book = try FixtureBook.rated.open(atPage: false)
            let window = BookWindow(showing: book, width: width, height: 2400)
            defer { window.close() }
            try window.expect(rated) { window.words("rated-cheese") }
            #expect(
                window.words("home-part")
                    == ["Your ratings", "Latest tastings", "Not rated yet · 24"]
            )
            let entries = window.elements("rated-cheese").map(\.frame)
            let isInTwoColumns = columnCount > 1
            #expect((entries[8].minX > entries[7].maxX) == isInTwoColumns)
            #expect((entries[8].minY == entries[0].minY) == isInTwoColumns)

            let latest = try #require(window.elements("latest-tasting").first).frame
            let notRated = try #require(window.elements("contents-entry").first).frame
            let lastEntry = entries.map(\.maxY).max() ?? 0
            #expect((latest.minY > lastEntry) == (columnCount < 3))
            #expect((notRated.minX > latest.maxX) == (columnCount == 2))
        }

        @Test func eachRowSaysWhatItShows() throws {
            let book = try FixtureBook.cheeses.open(atPage: false)
            let window = BookWindow(showing: book, width: 640, height: 1600)
            defer { window.close() }
            let today = Day.today.formattedBriefly()
            try window.expect([
                "Brie de Meaux: Rated 5 out of 5; 1 tasting; last tasted \(today)",
                "Mozzarella di Bufala Campana: Rated 4.5 out of 5; 2 tastings; last tasted \(today)",
                "Comté: Rated 4 out of 5; 4 tastings; last tasted \(today)",
            ]) {
                window.elements("rated-cheese").map { "\($0.label ?? ""): \($0.value ?? "")" }
            }
            #expect(window.words("home-counts") == ["4 cheeses · 3 rated · 3 tasted · 2 made"])
            #expect(window.words("latest-tasting").count == 5)
            #expect(window.words("contents-entry") == ["Roquefort"])
        }

        @Test func aRowTurnsToItsPageAndALatestTastingOpensTheTastings() throws {
            let book = try FixtureBook.cheeses.open(atPage: false)
            let comte = book.snapshot.cheeses[1]
            let window = BookWindow(showing: book, width: 640, height: 1600)
            defer { window.close() }
            try window.expect(3) { window.elements("rated-cheese").count }
            try window.click(window.elements("latest-tasting").last)
            try window.expect(1) { book.screens.count }
            #expect(book.place == .home)
            book.screens = []
            try window.expect(3) { window.elements("rated-cheese").count }
            try window.click(window.elements("rated-cheese").last)
            try window.expect(.page(comte)) { book.place }
        }

        /// As soon as one of the cheeses offered has its stars, the ratings are there.
        @Test func whileNothingIsRatedHomeLeadsToTheTastingsOfTheCheesesItOffers() throws {
            let book = try TestOpenBook(starterFile: .init(), opensAtPage: false).book
            let window = BookWindow(showing: book, width: 1376, height: 1000)
            defer { window.close() }
            try window.expect(6) { window.elements("cheese-to-rate").count }
            #expect(window.words("home-counts") == ["40 cheeses · none rated yet"])
            #expect(window.words("home-part") == ["Your ratings", "How the notebook works"])
            #expect(window.words("browse-all") == ["Browse all 40 in Contents"])
            #expect(window.elements("continue-button").isEmpty)
            try window.click(window.elements("cheese-to-rate").first)
            let cheddar = try #require(book.snapshot.cheeses.first { $0.name == "Cheddar" })
            try window.expect([.tastings(cheddar)]) { book.screens }

            let tasting = try #require(book.change { try $0.addTasting(to: cheddar) })
            book.change { _ in tasting.rating = .four }
            book.screens = []
            try window.expect(["Cheddar"]) { window.words("rated-cheese") }
            #expect(window.elements("cheese-to-rate").isEmpty)
        }

        @Test func anEmptyBookSaysSoAndMakesItsFirstPage() throws {
            let book = try TestOpenBook().book
            let window = BookWindow(showing: book)
            defer { window.close() }
            let words = ["CheeseWiz", "The book is empty. A new cheese makes its first page."]
            try window.expect(words) { window.words("page-title", "home-empty") }
            #expect(window.elements("home-part").isEmpty)
            try window.click(window.elements("first-cheese-button").first)
            try window.expect(1) { book.snapshot.cheeses.count }
            #expect(book.place == .page(book.snapshot.cheeses[0]))
        }
    }
#endif
