import Foundation
import Testing

@testable import CheeseWizCore

/// What the maps are given: regions made from the book's values, and the Atlas's pins
/// made from Contents.
struct MappedRegionTests {
    let testBook: TestBook
    let book: Book
    let region: AttributeKind

    init() throws {
        testBook = try TestBook()
        book = testBook.book
        region = try testBook.kind("region")
    }

    private func atlas(showing filter: ContentsFilter = .all) throws -> Atlas {
        Atlas(try book.snapshot().contents(groupedBy: .kind(region), showing: filter))
    }

    @Test func aRegionWithAPlaceIsPinnedUnderItsOwnIdentifier() throws {
        let jura = try book.value(ofKind: region, named: "Jura, France")
        try book.setPlace(RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000), of: jura)

        let pinned = try #require(MappedRegion(jura))
        #expect(pinned.id == jura.recordIdentifier)
        #expect(pinned.name == "Jura, France")
        #expect([pinned.latitude, pinned.longitude, pinned.spanMeters] == [46.7, 5.9, 120_000])
    }

    @Test func aValueWithNoPlaceIsNotPinned() throws {
        #expect(MappedRegion(try book.value(ofKind: region, named: "Jura, France")) == nil)
        #expect(MappedRegion(try book.value(ofKind: testBook.kind("milk"), named: "Cow")) == nil)
    }

    /// Half of the 20 km that a map shows at the least: about 0.09 degrees from north to south.
    @Test func regionsOnOneSpotAreFoundWhateverStandsBetweenThem() throws {
        func region(_ name: String, _ latitude: Double) throws -> MappedRegion {
            let place = try RegionPlace(latitude: latitude, longitude: 2.99, spanMeters: 1_000)
            return MappedRegion(id: UUID(), name: name, place: place)
        }
        let regions = try [
            region("Aveyron", 43.98), region("Brie", 48.85), region("Roquefort", 43.98),
            region("Next to Brie", 48.93), region("Not so near", 44.08),
        ]
        #expect(
            MappedRegion.closeTogether(regions).map { $0.map(\.name) }
                == [["Aveyron", "Roquefort"], ["Brie", "Next to Brie"]]
        )
    }

    @Test func theAtlasHasAPinForEachPlacedRegionWithItsCheesesInPageOrder() throws {
        let morbier = book.addCheese(named: "Morbier")
        let comte = book.addCheese(named: "Comté")
        let mystery = book.addCheese()
        let jura = try testBook.addValue(kindKey: "region", named: "Jura", tickedOn: morbier)
        try book.tick(jura, on: comte)
        try book.tick(jura, on: mystery)
        let alps = try testBook.addValue(kindKey: "region", named: "Alps", tickedOn: comte)
        let place = try RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000)
        for value in [jura, alps] { try book.setPlace(place, of: value) }

        let atlas = try atlas()
        #expect(atlas.unplaced.isEmpty)
        #expect(atlas.cheesesWithoutRegion == 0)
        let pins = atlas.pins
        #expect(pins.map(\.region.name) == ["Alps", "Jura"])
        #expect(pins.map(\.id) == [alps.recordIdentifier, jura.recordIdentifier])
        #expect(pins.map { $0.cheeses.map(\.name) } == [["Comté"], ["Comté", "Morbier", ""]])
        #expect(
            pins[1].cheeses.map(\.id)
                == [comte.recordIdentifier, morbier.recordIdentifier, mystery.recordIdentifier]
        )
    }

    /// Every cheese Contents shows is under a pin, under a region the Atlas names, or
    /// counted.
    @Test func theAtlasSaysWhichCheesesItHasNoPinFor() throws {
        let comte = book.addCheese(named: "Comté")
        let morbier = book.addCheese(named: "Morbier")
        for name in ["Feta", "Gouda"] { book.addCheese(named: name) }
        let jura = try testBook.addValue(kindKey: "region", named: "Jura", tickedOn: comte)
        try book.setPlace(RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000), of: jura)
        // Neither was ever found on the map.
        _ = try testBook.addValue(kindKey: "region", named: "Valley", tickedOn: comte)
        _ = try testBook.addValue(kindKey: "region", named: "Alpage", tickedOn: morbier)
        // Of another kind, so Feta still has no region.
        _ = try testBook.addValue(
            kindKey: "milk",
            named: "Sheep",
            tickedOn: try #require(try book.snapshot().cheeses.first { $0.name == "Feta" })
        )

        let atlas = try atlas()
        #expect(atlas.pins.map(\.region.name) == ["Jura"])
        #expect(atlas.unplaced == ["Alpage", "Valley"])
        #expect(atlas.cheesesWithoutRegion == 2)
        #expect(try self.atlas(showing: .tasted) == Atlas([]))
    }

    /// The Show filter of Contents narrows the Atlas as it narrows the list.
    @Test func theAtlasLeavesOutARegionWithNoCheeseToShow() throws {
        let comte = book.addCheese(named: "Comté")
        let feta = book.addCheese(named: "Feta")
        let jura = try testBook.addValue(kindKey: "region", named: "Jura", tickedOn: comte)
        let greece = try testBook.addValue(kindKey: "region", named: "Greece", tickedOn: feta)
        let place = try RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000)
        for value in [jura, greece] { try book.setPlace(place, of: value) }
        _ = try book.addTasting(to: feta)

        #expect(try atlas(showing: .tasted).pins.map(\.region.name) == ["Greece"])
    }
}
