import CheeseWizCore
import Foundation
import SwiftUI
import Testing

@testable import CheeseWiz

/// What a search in Contents leaves of it, and what is said of that.
@MainActor
struct ContentsSearchTests {
    /// Brie, Comté and Edam, in three countries. Brie is tasted, and Comté tasted and made.
    private let book: OpenBook
    private let region: AttributeKind

    init() throws {
        let book = try TestOpenBook(cheeses: "Brie", "Comté", "Edam").book
        let region = try #require(book.kinds.kind(forKey: "region"))
        for (cheese, place) in zip(
            book.snapshot.cheeses, ["Brie, France", "Jura, France", "North Holland"]
        ) {
            let value = try #require(book.change { try $0.value(ofKind: region, named: place) })
            book.change { try $0.tick(value, on: cheese) }
        }
        for cheese in book.snapshot.cheeses.prefix(2) {
            book.change { try $0.addTasting(to: cheese) }
        }
        book.change { try $0.addBatch(to: book.snapshot.cheeses[1]) }
        (self.book, self.region) = (book, region)
    }

    private func look(for query: String, showing filter: ContentsFilter = .all) {
        book.contents.query = query
        book.contents.filter = filter
    }

    private func summary() throws -> ContentsSummary {
        try book.contentsSummary.get()
    }

    // MARK: What is listed

    @Test func theListIsNarrowedWithoutRegardToCaseAndAccents() throws {
        #expect(try book.outline() == ["B: Brie", "C: Comté", "E: Edam"])
        look(for: "COMTE")
        #expect(try book.outline() == ["C: Comté"])
        look(for: "édam ")
        #expect(try book.outline() == ["E: Edam"])
        // Found by their regions.
        look(for: "france")
        #expect(try book.outline() == ["B: Brie", "C: Comté"])
        look(for: "  ")
        #expect(try book.outline() == ["B: Brie", "C: Comté", "E: Edam"])
    }

    @Test func aCheeseIsListedWhenItIsFoundAndShown() throws {
        look(for: "france", showing: .made)
        #expect(try book.outline() == ["C: Comté"])
        look(for: "france", showing: .notYetTried)
        #expect(try book.outline() == [])
        look(for: "holland", showing: .notYetTried)
        #expect(try book.outline() == ["E: Edam"])
    }

    /// Brie has a second region, and is under both of its headings in what is left.
    @Test func whatIsFoundStaysUnderItsHeadings() throws {
        let second = try #require(book.change { try $0.value(ofKind: region, named: "Meaux") })
        book.change { try $0.tick(second, on: book.snapshot.cheeses[0]) }
        book.contents.grouping = .kind(region)
        look(for: "brie")
        #expect(try book.outline() == ["Brie, France: Brie", "Meaux: Brie"])
        #expect(try summary().words == "1 of 3 cheeses matches “brie”")
        book.contents.grouping = .rating
        look(for: "france")
        #expect(try book.outline() == ["Tasted, not rated: Brie, Comté"])
    }

    @Test func recipesAreFoundByTheirNames() throws {
        for name in ["Gougères", "Fondue", "Gratin"] {
            book.change { try $0.addRecipe(named: name, kind: .dish) }
        }
        let comte = book.snapshot.cheeses[1]
        let gougeres = try #require(book.snapshot.recipes.first { $0.name == "Gougères" })
        book.change { try $0.link(gougeres, to: comte) }
        func recipes() throws -> [String] { try book.contentsListing.get().recipes.map(\.name) }
        #expect(try recipes() == ["Fondue", "Gougères", "Gratin"])
        look(for: "GOUGERES")
        #expect(try recipes() == ["Gougères"])
        #expect(try book.outline() == ["C: Comté"])
        // What the list shows of the cheeses has nothing to do with the recipes.
        look(for: "gratin", showing: .tasted)
        #expect(try recipes() == ["Gratin"])
        #expect(
            try summary() == .init(words: "0 of 3 cheeses match “gratin”", offersToClearSearch: true)
        )
    }

    @Test func thePinsOfTheAtlasAreNarrowedToo() throws {
        let book = try TestOpenBook(starterFile: .init()).book
        book.contents.layout = .atlas
        let all = try book.atlas.get().pins
        book.contents.query = "comte"
        let pins = try book.atlas.get().pins
        #expect(pins.count < all.count)
        // Morbier is from Franche-Comté.
        #expect(Set(pins.flatMap { $0.cheeses.map(\.name) }) == ["Comté", "Morbier"])
        book.contents.query = "wensleydale"
        #expect(try book.atlas.get() == Atlas([]))
    }

    @Test func aSearchThatFindsOnlyARecipeSaysSoOnTheMapWhichHasNone() throws {
        book.change { try $0.addRecipe(named: "Gratin", kind: .dish) }
        look(for: "gratin")
        #expect(try summary().nothing == nil)
        book.contents.layout = .atlas
        #expect(try summary().nothing == .onTheMap)
        #expect(try summary().words == "No cheese matches “gratin”. A recipe in the list does.")
        #expect(try summary().offersToClearSearch)
    }

    /// The list is not kept as it was before a change.
    @Test func aChangeOfTheBookIsFoundInTheSameSearch() throws {
        look(for: "france")
        #expect(try book.outline() == ["B: Brie", "C: Comté"])
        try book.delete(#require(book.snapshot.cheeses.first))
        #expect(try book.outline() == ["C: Comté"])
    }

    /// An empty book has no field that could show or clear it.
    @Test func aSearchDoesNotNarrowTheRecipesOfAnEmptiedBook() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        book.change { try $0.addRecipe(named: "Fondue", kind: .dish) }
        book.contents.query = "brie"
        #expect(try book.contentsListing.get().recipes.isEmpty)
        try book.delete(#require(book.snapshot.cheeses.first))
        #expect(try book.contentsListing.get().recipes.map(\.name) == ["Fondue"])
    }

    @Test func theSearchIsStillThereAfterAPageButNotWhereATagLeads() throws {
        book.openContents()
        look(for: "france")
        book.turn(to: book.snapshot.cheeses[1])
        book.openContents()
        #expect(book.contents.query == "france")
        book.turn(to: book.snapshot.cheeses[1])
        let value = try #require(book.regions(of: book.snapshot.cheeses[2]).first)
        book.openContents(at: value)
        #expect(book.contents.query.isEmpty)
        #expect(try book.outline().last == "North Holland: Edam")
        book.goBack()
        book.goBack()
        #expect(book.place == .contents)
        #expect(book.contents.query == "france")
    }

    // MARK: What is said

    @Test func theCountSaysWhatOfTheBookMatches() throws {
        #expect(try summary() == .init(words: "3 cheeses"))
        book.contents.filter = .tasted
        #expect(try summary() == .init(words: "Showing 2 of 3"))
        look(for: " france ")
        #expect(
            try summary() == .init(words: "2 of 3 cheeses match “france”", offersToClearSearch: true)
        )
        look(for: "france", showing: .made)
        #expect(
            try summary()
                == .init(words: "Showing 1 of 2 that match “france”", offersToClearSearch: true)
        )
    }

    @Test(arguments: ContentsFilter.allCases)
    func whatIsNotInTheBookIsSaidToBeMissing(showing filter: ContentsFilter) throws {
        look(for: "wensleydale", showing: filter)
        #expect(
            try summary()
                == .init(
                    words: "Nothing in the book matches “wensleydale”.", nothing: .inTheBook,
                    offersToClearSearch: true
                )
        )
    }

    /// Showing every cheese is offered where that would find something.
    @Test(arguments: [
        (
            ContentsFilter.tasted, "edam",
            "No tasted cheese matches “edam”. One cheese that is not tasted does."
        ),
        (
            .made, "brie",
            "No cheese you have made matches “brie”. One cheese that is not made does."
        ),
        (
            .notYetTried, "france",
            "No cheese still to try matches “france”. 2 cheeses already tasted or made do."
        ),
    ])
    func whatIsFoundAndNotShownIsSaidToBeThere(
        showing filter: ContentsFilter, query: String, words: String
    ) throws {
        look(for: query, showing: filter)
        #expect(
            try summary()
                == .init(
                    words: words, nothing: .among(filter),
                    offersToClearSearch: true
                )
        )
        book.contents.filter = .all
        #expect(try summary().nothing == nil)
        #expect(try book.contentsListing.get().cheeseCount > 0)
    }

    /// An entry shows the name and the regions, and says where else a word was found.
    @Test func anEntrySaysWhereItWasFoundIfItDoesNotShowIt() throws {
        let comte = book.snapshot.cheeses[1]
        book.changeAbout(comte, to: "Nutty")
        let milk = try #require(book.kinds.kind(forKey: "milk"))
        let cow = try #require(book.change { try $0.value(ofKind: milk, named: "Cow") })
        book.change { try $0.tick(cow, on: comte) }
        func place(of query: String) throws -> String? {
            look(for: query)
            let result = try #require(book.contentsListing.get().result(for: comte))
            return SearchWords(result: result, query: query, kinds: book.kinds).matchedOutOfSight
        }
        #expect(try place(of: "comte") == nil)
        #expect(try place(of: "jura comte") == nil)
        #expect(try place(of: "cow") == "matched: milk")
        #expect(try place(of: "comte nutty") == "matched: description")
        #expect(try book.contentsListing.get().result(for: book.snapshot.cheeses[0]) == nil)
    }

    // MARK: The room there is

    /// The narrowest iPhone, one upright, and the smallest and a larger one on their sides
    /// between their safe areas. Then iPads upright and on their sides.
    @Test(arguments: [
        (320, ContentsFit.Bar.stacked, 1), (393, .stacked, 1), (568, .stacked, 1),
        (750, .oneLine, 2), (744, .oneLine, 2), (1024, .oneLine, 2), (1194, .oneLine, 3),
        (1376, .oneLine, 3),
    ])
    func theBarAndTheColumnsFillTheWidth(
        width: CGFloat, bar: ContentsFit.Bar, columnCount: Int
    ) {
        func fit(
            _ typeSize: DynamicTypeSize, textScale: CGFloat, isLow: Bool = false
        ) -> ContentsFit {
            ContentsFit(
                width: width, isLow: isLow, spacing: Theme.notebook.spacing, typeSize: typeSize,
                textScale: textScale
            )
        }
        let usual = fit(.large, textScale: 1)
        #expect(usual.bar == bar)
        // Two lines of it would leave no room for the list over a keyboard.
        let onItsSide = fit(.large, textScale: 1, isLow: true)
        #expect(onItsSide.bar == (bar == .stacked ? .fieldOnly : bar))
        #expect(usual.columnCount == columnCount)
        #expect(usual.namesMenus == (width > 1000))
        let largest = fit(.accessibility5, textScale: 3)
        #expect(largest.bar == .fieldOnly)
        #expect(largest.columnCount == 1)
    }

    /// Whatever is chosen, on the narrowest iPhone and just where the bar changes, at the usual
    /// text size, the largest of the usual ones and the first and the largest of those for
    /// accessibility. What does not fit would make it wider.
    @Test(
        arguments: [320, 393, 667, 726, 744, 826, 1024],
        [DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5]
    )
    func theBarFitsTheWindow(width: CGFloat, at typeSize: DynamicTypeSize) {
        for grouping in ContentsGrouping.all(of: book.kinds) {
            for filter in ContentsFilter.allCases {
                book.contents = ContentsArrangement(grouping: grouping, filter: filter)
                let bar = BarInWindow(book: book, width: width).dynamicTypeSize(typeSize)
                let room = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
                let size = HostingController(rootView: bar).sizeThatFits(in: room)
                #expect(size.width <= width, "\(grouping.title), \(filter.title)")
            }
        }
    }
}

/// The bar and what is above the list, arranged as `ContentsPage` has them arranged.
private struct BarInWindow: View {
    let book: OpenBook
    let width: CGFloat
    @ScaledMetric(relativeTo: .caption) private var textScale: CGFloat = 1
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let fit = ContentsFit(
            width: width, isLow: false, spacing: theme.spacing, typeSize: typeSize,
            textScale: textScale
        )
        VStack {
            ContentsBar(book: book, fit: fit)
            ContentsHeader(book: book, fit: fit).pageColumn(upTo: \.widePageWidth)
        }
    }
}
