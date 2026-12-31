import CheeseWizCore
import Foundation
import SwiftUI
import Testing

@testable import CheeseWiz

/// How Contents is opened and arranged. `ContentsOnMacTests` has what it draws.
@MainActor
struct ContentsTests {
    @Test func contentsStaysArrangedAsTheReaderLeftIt() throws {
        let book = try FixtureBook.cheeses.open()
        let milk = try #require(book.kinds.kind(forKey: "milk"))
        book.openContents()
        book.contents = ContentsArrangement(layout: .atlas, grouping: .kind(milk), filter: .made)
        book.returnToLastPage()
        book.openContents()
        #expect(book.contents.layout == .atlas)
        #expect(book.contents.grouping == .kind(milk))
        #expect(book.contents.filter == .made)
    }

    /// The reader had left Contents as a map of the cheeses made. The tag's cheese is not
    /// one of them.
    @Test func openingContentsAtAValueShowsItsHeading() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let book = test.book
        let brie = try #require(book.lastPage)
        let tag = try #require(book.kinds.kind(forKey: "tag"))
        let value = try #require(book.change { try $0.value(ofKind: tag, named: "gift") })
        book.change { try $0.tick(value, on: brie) }
        book.contents = ContentsArrangement(layout: .atlas, filter: .made)

        book.openContents(at: value)
        #expect(book.place == .contents)
        #expect(book.contents.layout == .list)
        #expect(book.contents.grouping == .kind(tag))
        #expect(book.headingToOpenAt == .value(value))
        #expect(try book.contentsListing.get().groups.map(\.heading) == [.value(value), .none])
    }

    @Test func contentsFollowsTheBook() throws {
        let test = try TestOpenBook(cheeses: "Brie", "Comté")
        let brie = try #require(test.book.lastPage)
        #expect(try test.book.outline() == ["B: Brie", "C: Comté"])
        test.book.rename(brie, to: "Zamorano")
        test.book.openContents()
        #expect(try test.book.outline() == ["C: Comté", "Z: Zamorano"])
        #expect(try test.savedNames() == ["Comté", "Zamorano"])
        test.book.contents.filter = .tasted
        #expect(try test.book.outline() == [])
        test.book.change { try $0.addTasting(to: brie) }
        #expect(try test.book.outline() == ["Z: Zamorano"])
    }

    /// A starter cheese's region has a place on the map. The two cheeses made here have a
    /// region with no place, and none.
    @Test func theAtlasShowsTheRegionsOfTheCheesesShown() throws {
        let book = try TestOpenBook(starterFile: .init()).book
        let starter = try #require(book.lastPage)
        let region = try #require(book.kinds.kind(forKey: "region"))
        let nowhere = try #require(book.change { try $0.value(ofKind: region, named: "Nowhere") })
        let unplaced = try #require(book.change { $0.addCheese(named: "Unplaced") })
        book.change { try $0.tick(nowhere, on: unplaced) }
        let regionless = try #require(book.change { $0.addCheese(named: "Regionless") })
        #expect(try book.atlas.get().pins.count > 1)

        book.contents.filter = .tasted
        #expect(try book.atlas.get() == Atlas([]))
        for cheese in [starter, unplaced, regionless] {
            book.change { try $0.addTasting(to: cheese) }
        }
        let atlas = try book.atlas.get()
        #expect(Set(atlas.pins.map { $0.cheeses.map(\.name) }) == [[starter.name]])
        #expect(atlas.unplaced == ["Nowhere"])
        #expect(atlas.cheesesWithoutRegion == 1)
    }

    @Test func everyHeadingHasItsWords() throws {
        let kinds = try AttributeKinds.bundled()
        #expect(ContentsGrouping.alphabetical.title(of: .none) == "Other")
        #expect(ContentsGrouping.alphabetical.title(of: .letter("B")) == "B")
        #expect(
            kinds.all.map { ContentsGrouping.kind($0).title(of: .none) }
                == ["No category", "No region", "No milk", "No texture", "No rennet", "No tags"]
        )
        let ofRatings = [5, 4, 3, 2, 1].map(ContentsHeading.stars) + [.unrated, .none]
        #expect(
            ofRatings.map(ContentsGrouping.rating.title(of:)) == [
                "5 stars", "4 to 4½", "3 to 3½", "2 to 2½", "1 to 1½", "Tasted, not rated",
                "Not tasted",
            ]
        )
        #expect(
            ContentsGrouping.all(of: kinds).map { String(localized: $0.title) }
                == ["A–Z", "Rating", "Category", "Region", "Milk", "Texture", "Rennet", "Tag"]
        )
    }

    /// The narrowest iPhone, at the usual text size, the largest of the usual ones and the
    /// first and the largest of those for accessibility.
    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5])
    func anEntryFitsTheNarrowestPhone(at typeSize: DynamicTypeSize) throws {
        let book = try FixtureBook.cheeses.open()
        var rows = try book.contentsListing.get().groups.flatMap(\.rows)
        // Roquefort once more, tasted now, for all three things that can stand at the edge.
        let roquefort = try #require(rows.last?.cheese)
        book.change { try $0.addTasting(to: roquefort) }
        rows.append(try #require(book.contentsListing.get().groups.last?.rows.last))
        #expect(rows.map(\.averageRating?.stars) == [5, 4, 4.5, nil, nil])
        #expect(rows.map(\.isTasted) == [true, true, true, false, true])
        for row in rows {
            let entry = CheeseEntry(
                row: row, regions: ["Provence-Alpes-Côte d’Azur, France"], isLastPage: true
            ) {}
            // A letter may reach a little over the edge of its line.
            let column = entry.dynamicTypeSize(typeSize)
                .frame(width: 320 - 2 * Theme.notebook.spacing.pageMargin.width)
                .padding(.horizontal, 2)
            // What is drawn beside the column is cut off on a phone.
            let (whole, cut) = (column.padding(60), column.clipped().padding(60))
            #expect(try picture(of: whole) == picture(of: cut), "\(row.cheese.name)")
        }
    }

    @Test func thePageTheReaderCameFromIsDrawnInBold() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        #expect(try picture(in: book) == picture(in: book))
        #expect(try picture(in: book, isLastPage: true) != picture(in: book))
    }

    @Test func eachRatingAndHavingNoneAndNotBeingTastedAreDrawnDifferently() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        let brie = try #require(book.lastPage)
        var pictures = [try picture(in: book)]
        let tasting = try #require(book.change { try $0.addTasting(to: brie) })
        pictures.append(try picture(in: book))
        for rating in StarRating.allCases {
            book.change { _ in tasting.rating = rating }
            pictures.append(try picture(in: book))
        }
        #expect(Set(pictures).count == 2 + StarRating.allCases.count)
    }

    /// The dots of a cheese lead to its rating. A recipe has nothing for them to lead to.
    @Test func onlyACheeseHasDotsAfterItsName() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        let recipe = try #require(book.change { try $0.addRecipe(named: "Fondue", kind: .dish) })
        let row = try #require(book.contentsListing.get().groups.first?.rows.first)
        let ofRecipe = RecipeEntry(recipe: recipe, cheeses: [row.cheese]) {}
        let ofCheese = CheeseEntry(row: row, regions: [], isLastPage: false) {}
        #expect(try drawsInTheMiddle(ofRecipe) == false)
        #expect(try drawsInTheMiddle(ofCheese))
    }

    /// Whether anything is drawn past the short name and short of the right edge.
    private func drawsInTheMiddle(_ entry: some View) throws -> Bool {
        let line = entry.frame(width: 600)
        let middle = line.mask(Rectangle().frame(width: 200))
        // A view that draws nothing at all gives no picture.
        return try picture(of: middle.background(.white))
            != picture(of: line.hidden().background(.white))
    }

    /// The entry of the only cheese in a book.
    private func picture(in book: OpenBook, isLastPage: Bool = false) throws -> Data {
        let row = try #require(book.contentsListing.get().groups.first?.rows.first)
        let entry = CheeseEntry(row: row, regions: [], isLastPage: isLastPage) {}
        return try picture(of: entry.frame(width: 300))
    }

    private func picture(of view: some View) throws -> Data {
        let image = try #require(ImageRenderer(content: view).cgImage)
        return try #require(image.dataProvider?.data) as Data
    }
}

extension OpenBook {
    /// Contents as text: each heading with the names under it.
    func outline() throws -> [String] {
        try contentsListing.get().groups.map { group in
            let names = group.rows.map(\.cheese.displayName).joined(separator: ", ")
            return "\(contents.grouping.title(of: group.heading)): \(names)"
        }
    }
}
