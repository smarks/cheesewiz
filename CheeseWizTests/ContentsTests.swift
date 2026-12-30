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
        #expect(try book.contentsGroups.get().map(\.heading) == [.value(value), .none])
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
        #expect(
            kinds.all.map { String(localized: ContentsGrouping.kind($0).title) }
                == ["Category", "Region", "Milk", "Texture", "Rennet", "Tag"]
        )
    }

    @Test func thePageTheReaderCameFromIsDrawnInBold() throws {
        let book = try TestOpenBook(cheeses: "Brie").book
        let row = try #require(book.contentsGroups.get().first?.rows.first)
        func picture(isLastPage: Bool) throws -> CFData {
            let entry = CheeseEntry(row: row, regions: [], isLastPage: isLastPage) {}
            let image = try #require(ImageRenderer(content: entry.frame(width: 300)).cgImage)
            return try #require(image.dataProvider?.data)
        }
        #expect(try picture(isLastPage: false) == picture(isLastPage: false))
        #expect(try picture(isLastPage: true) != picture(isLastPage: false))
    }
}

extension OpenBook {
    /// Contents as text: each heading with the names under it.
    func outline() throws -> [String] {
        try contentsGroups.get().map { group in
            let names = group.rows.map(\.cheese.displayName).joined(separator: ", ")
            return "\(contents.grouping.title(of: group.heading)): \(names)"
        }
    }
}
