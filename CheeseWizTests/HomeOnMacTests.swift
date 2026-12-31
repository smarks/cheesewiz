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
            let notRated = try #require(window.elements("cheese-to-rate").first).frame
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
            #expect(window.words("cheese-to-rate") == ["Roquefort"])
            #expect(
                window.elements("rating").map { "\($0.label ?? ""): \($0.value ?? "")" }
                    == ["Rating of Roquefort: Not rated"]
            )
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

        @Test func whileNothingIsRatedHomeOffersSixCheesesAndTheWaysToTheRest() throws {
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
            try window.expect(.page(cheddar)) { book.place }

            // Rated away from Home, it is among the ratings when Home is opened.
            let tasting = try #require(book.change { try $0.addTasting(to: cheddar) })
            book.change { _ in tasting.rating = .four }
            book.openHome()
            try window.expect(["Cheddar"]) { window.words("rated-cheese") }
            #expect(window.words("cheese-to-rate").count == 3)
        }

        /// Two clicks come before the row is drawn again.
        @Test func starsAreClickedWhereTheCheeseStandsAndTheirTastingIsWrittenOn() async throws {
            let book = try TestOpenBook(starterFile: .init(), opensAtPage: false).book
            let brie = try #require(book.snapshot.cheeses.first { $0.name == "Brie de Meaux" })
            let shown = BookWindow(showing: book, width: 640, height: 1000)
            defer { shown.close() }
            let window = shown.window
            func stars() -> SpokenElement? {
                window.elements("rating").first { $0.label == "Rating of Brie de Meaux" }
            }
            func places() -> [CGRect] {
                (window.elements("cheese-to-rate") + window.elements("rating")).map(\.frame)
            }
            try await wait { stars() != nil }
            let before = places()
            #expect(before.count == 12)
            try await window.clickAtRest(at: star(4)) { stars() }
            try window.click(try #require(stars()), at: star(2))
            try await wait { stars()?.value == "2 out of 5" }
            let tasting = try #require(book.snapshot.tastings(of: brie).first)
            #expect(book.snapshot.tastings(of: brie).count == 1)
            #expect(tasting.rating == .two)

            // Nothing moves as the stars and the button beside them come, or go again.
            try await wait { !window.elements("add-notes").isEmpty }
            #expect(window.elements("add-notes").map(\.label) == ["Add notes on Brie de Meaux"])
            try shown.keepPicture(named: "Home with first stars, Mac")
            #expect(
                window.elements("home-counts").map(\.value)
                    == ["40 cheeses · 1 rated · 1 tasted · 0 made"]
            )
            #expect(places() == before)
            try await window.clickAtRest(at: star(2)) { stars() }
            try await wait { stars()?.value == "Not rated" }
            #expect(window.elements("home-counts").map(\.value) == ["40 cheeses · none rated yet"])
            #expect(places() == before)
            try await window.clickAtRest(at: star(5)) { stars() }
            try await wait { stars()?.value == "5 out of 5" }
            #expect(places() == before)
            #expect(book.snapshot.tastings(of: brie).count == 1)

            try await window.clickAtRest { window.elements("add-notes").first }
            try await wait {
                (window.firstResponder as? NSTextView) != nil
                    && !window.elements("finish-tasting-notes").isEmpty
            }
            try window.press(PressedKey.letterX)
            try await wait { tasting.notes == "x" }
            book.goBack()
            try await wait { stars()?.value == "5 out of 5" }
            #expect(places() == before)
        }

        /// The middle of one of the five, counted from 1.
        private func star(_ number: Int) -> UnitPoint {
            UnitPoint(x: (Double(number) - 0.5) / 5, y: 0.5)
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
