import CheeseWizCore
import SwiftUI
import Testing

@testable import CheeseWiz

@MainActor
struct HomeTests {
    // MARK: What it lists

    @Test func aNewBookOffersTheFamiliarCheesesToRateFirst() throws {
        let book = try TestOpenBook(starterFile: .init(), opensAtPage: false).book
        let lists = try book.homeLists.get()
        #expect(lists.cheeses.rated.isEmpty)
        #expect(lists.latestTastings.isEmpty)
        #expect(
            lists.offers.map(\.cheese.name) == [
                "Cheddar", "Brie de Meaux", "Mozzarella di Bufala Campana", "Parmigiano Reggiano",
                "Gouda", "Feta",
            ]
        )
    }

    /// A tasting alone is no rating.
    @Test func theFirstStarsPutTheCheeseAmongTheRatings() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté").book
        let comte = try #require(book.snapshot.cheeses.last)
        let tasting = try #require(book.change { try $0.addTasting(to: comte) })
        var lists = try book.homeLists.get()
        #expect(lists.offers.map(\.cheese.name) == ["Brie", "Comté"])
        #expect(lists.latestTastings.map(\.rating) == [nil])

        book.change { _ in tasting.rating = .four }
        lists = try book.homeLists.get()
        #expect(lists.rated.map(\.cheese.name) == ["Comté"])
        #expect(lists.latestTastings.map(\.rating) == [.four])
        #expect(lists.offers.map(\.cheese.name) == ["Brie"])
    }

    @Test func aBookWithRatingsShowsThemAllFiveTastingsAndThreeCheesesNotRated() throws {
        let book = try FixtureBook.rated.open(atPage: false)
        let lists = try book.homeLists.get()
        #expect(
            lists.rated.map(\.cheese.name) == [
                "Brie de Meaux", "Parmigiano Reggiano", "Comté", "Humboldt Fog", "Gruyère",
                "Roquefort", "Tomme de Savoie", "Manchego", "Cheddar", "Époisses", "Stilton",
                "Gouda", "Morbier", "Mozzarella di Bufala Campana", "Havarti", "Limburger",
            ]
        )
        #expect(
            lists.latestTastings.map(\.cheese.name) == [
                "Roquefort", "Brie de Meaux", "Tomme de Savoie", "Comté", "Brie de Meaux",
            ]
        )
        #expect(lists.latestTastings.first?.notes == "Salty, sheepy, better with pear.")
        #expect(lists.cheeses.notRated.count == 24)
        #expect(
            lists.offers.map(\.cheese.name) == [
                "Camembert de Normandie", "Brillat-Savarin", "Brunost",
            ]
        )
        #expect(lists.cheeses.tastedCount == 17)
        #expect(lists.cheeses.madeCount == 2)
    }

    /// The screen over Home deletes it, and Home may be drawn before it is read again.
    @Test func aDeletedTastingCanStillBeDrawnWhileTheBookCannotBeRead() throws {
        let test = try TestOpenBook(cheeses: "Brie")
        let brie = try #require(test.book.lastPage)
        let tasting = try #require(test.book.change { try $0.addTasting(to: brie) })
        test.book.change { _ in tasting.rating = .five }
        _ = test.book.homeLists
        test.disk.isUnreadable = true
        test.book.change { try $0.delete(tasting) }
        #expect(test.book.troubles.map(\.kind) == [.reading])
        let drawn = try #require(try test.book.homeLists.get().latestTastings.first)
        #expect(drawn.rating == .five)
        let view = LatestTastings(book: test.book, tastings: [drawn]).frame(width: 300)
        #expect(ImageRenderer(content: view).cgImage != nil)
    }

    // MARK: Where it leads

    @Test func theCheesesNotRatedAreShownInContentsWhereTheyBegin() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté", "Edam").book
        let cheeses = book.snapshot.cheeses
        let tasting = try #require(book.change { try $0.addTasting(to: cheeses[0]) })
        book.change { _ in tasting.rating = .four }
        book.openHome()
        book.openContents(atNotRatedOf: try book.homeLists.get())
        #expect(book.place == .contents)
        #expect(book.headingToOpenAt == ContentsHeading.none)
        #expect(try book.outline() == ["4 to 4½: Brie", "Not tasted: Comté, Edam"])

        book.change { try $0.addTasting(to: cheeses[1]) }
        book.openContents(atNotRatedOf: try book.homeLists.get())
        #expect(book.headingToOpenAt == .unrated)
        #expect(
            try book.outline() == [
                "4 to 4½: Brie", "Tasted, not rated: Comté", "Not tasted: Edam",
            ]
        )
    }

    /// Whatever the reader had it arranged for before.
    @Test func allCheesesAndTheAtlasAreOpenedWithNothingLeftOut() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté").book
        book.contents = ContentsArrangement(layout: .atlas, grouping: .rating, filter: .made)
        book.openAllContents()
        #expect(book.place == .contents)
        #expect(book.contentsLayout == .list)
        #expect(try book.outline() == ["B: Brie", "C: Comté"])

        book.contents.filter = .made
        book.openAtlas()
        #expect(book.contentsLayout == .atlas)
        #expect(book.contents.filter == .all)
    }

    // MARK: How it is laid out

    /// Widths of windows, less the margins: the narrowest iPhone, an iPhone, an iPad mini and
    /// a large iPad held upright, and both on their side.
    @Test(arguments: [
        (320, 1), (402, 1), (744, 2), (1032, 2), (1133, 3), (1376, 3),
    ])
    func theColumnsAreAsManyAsTheWidthHasRoomFor(window: CGFloat, count: Int) {
        let width =
            min(window, Theme.notebook.spacing.widePageWidth)
            - 2 * Theme.notebook.spacing.pageMargin.width
        let arrangement = HomeArrangement(width: width, typeSize: .xxxLarge)
        #expect(arrangement.columnCount == count)
        let gaps = CGFloat(count - 1) * Columns.gap
        #expect(abs(arrangement.columnWidth * CGFloat(count) + gaps - width) < 0.01)
        #expect(HomeArrangement(width: width, typeSize: .accessibility1).columnCount == 1)
    }

    /// At the usual text size, the largest of the usual ones and the first and the largest of
    /// those for accessibility.
    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5])
    func aRatedCheeseFitsTheNarrowestPhone(at typeSize: DynamicTypeSize) throws {
        let book = try FixtureBook.rated.open()
        for name in ["Mozzarella di Bufala Campana", "Parmigiano Reggiano", "Comté"] {
            #expect(try fitsTheNarrowestPhone(entry(for: name, in: book), at: typeSize), "\(name)")
        }
    }

    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5])
    func theOtherPartsFitTheNarrowestPhone(at typeSize: DynamicTypeSize) throws {
        let book = try FixtureBook.rated.open()
        let lists = try book.homeLists.get()
        let latest = LatestTastings(book: book, tastings: lists.latestTastings)
        #expect(try fitsTheNarrowestPhone(latest, at: typeSize))
        #expect(try fitsTheNarrowestPhone(NotRatedYet(book: book, lists: lists), at: typeSize))
        #expect(try fitsTheNarrowestPhone(HowItWorks(), at: typeSize))
    }

    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5])
    func theHeadingFitsTheNarrowestPhoneWithALongNameToContinueWith(
        at typeSize: DynamicTypeSize
    ) throws {
        let book = try FixtureBook.rated.open()
        let name = "Mozzarella di Bufala Campana"
        book.turn(to: try #require(book.snapshot.cheeses.first { $0.name == name }))
        let heading = HomeHeading(book: book, isWide: false)
        #expect(try fitsTheNarrowestPhone(heading, at: typeSize))
    }

    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5])
    func theCheesesToRateFirstFitTheNarrowestPhone(at typeSize: DynamicTypeSize) throws {
        let book = try TestOpenBook(starterFile: .init(), opensAtPage: false).book
        let lists = try book.homeLists.get()
        #expect(lists.offers.count == 6)
        for offer in lists.offers.prefix(3) {
            book.starsOnHome(of: offer.cheese).wrappedValue = .five
        }
        for home in [lists, try book.homeLists.get()] {
            let part = FirstRatings(book: book, lists: home, columnCount: 1)
            #expect(try fitsTheNarrowestPhone(part, at: typeSize))
        }
    }

    /// Whether nothing of the view is drawn outside a column of that phone.
    private func fitsTheNarrowestPhone(
        _ part: some View, at typeSize: DynamicTypeSize
    ) throws -> Bool {
        // A letter may reach a little over the edge of its line.
        let column = part.dynamicTypeSize(typeSize)
            .frame(width: 320 - 2 * Theme.notebook.spacing.pageMargin.width)
            .padding(.horizontal, 2)
        let whole = try picture(of: column.padding(60))
        try #require(whole.contains { $0 != 0 }, "nothing is drawn")
        return try picture(of: column.clipped().padding(60)) == whole
    }

    /// Or they would stand over each other.
    @Test(arguments: [(200, 20), (174, 20), (173, 32), (120, 32)])
    func theStarsGoUnderANameThatLeavesThemNoRoom(width: CGFloat, height: Int) throws {
        let line = NameToEdge {
            Color.red.frame(width: 100, height: 20)
            DottedLeader()
            Color.red.frame(width: 50, height: 10)
        }
        let image = ImageRenderer(content: line.frame(width: width)).cgImage
        #expect(try #require(image).height == height)
    }

    private func entry(for name: String, in book: OpenBook) throws -> RatedEntry {
        let rated = try book.homeLists.get().cheeses.rated
        return RatedEntry(
            book: book, rated: try #require(rated.first { $0.cheese.name == name })
        )
    }

    private func picture(of view: some View) throws -> Data {
        let image = try #require(ImageRenderer(content: view).cgImage)
        return try #require(image.dataProvider?.data) as Data
    }
}
