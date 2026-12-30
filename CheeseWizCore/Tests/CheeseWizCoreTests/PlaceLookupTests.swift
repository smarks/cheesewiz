import Foundation
import Testing

@testable import CheeseWizCore

/// A lookup that knows a few places and asks no one.
private struct StandInPlaceLookup: PlaceLookup {
    let places: [PlaceSuggestion: RegionPlace]

    func suggestions(for typed: String) async throws -> [PlaceSuggestion] {
        places.keys.filter { $0.title.hasPrefix(typed) }.sorted { $0.name < $1.name }
    }

    func place(for suggestion: PlaceSuggestion) async throws -> FoundPlace {
        guard let place = places[suggestion] else { throw PlaceLookupError.notFound }
        return FoundPlace(name: suggestion.name, place: place)
    }
}

/// The lookup as a caller meets it, whoever answers.
struct PlaceLookupTests {
    private let jura = PlaceSuggestion(title: "Jura", subtitle: "France")
    private let swissJura = PlaceSuggestion(title: "Jura", subtitle: "Switzerland")

    /// From what was typed to a pin on the map.
    @Test func aRegionIsFoundAndKeptInTheBook() async throws {
        let place = try RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000)
        let lookup = StandInPlaceLookup(places: [jura: place, swissJura: place])
        let testBook = try TestBook()
        let offered = try await lookup.suggestions(for: "Ju")
        #expect(offered == [jura, swissJura])

        let found = try await lookup.place(for: offered[0])
        let value = try testBook.book.value(ofKind: testBook.kind("region"), named: found.name)
        try testBook.book.setPlace(found.place, of: value)

        let pinned = try #require(MappedRegion(value))
        #expect(pinned.name == "Jura, France")
        #expect(pinned.place == place)
    }

    @Test func aSuggestionIsNamedAsTheStarterRegionsAre() {
        #expect(jura.name == "Jura, France")
        #expect(PlaceSuggestion(title: "Khouribga, Morocco", subtitle: "").name == "Khouribga, Morocco")
    }

    /// Two places of one name are told apart by what is under the name.
    @Test func suggestionsOfOneNameAreTwoRows() {
        #expect(jura.id != swissJura.id)
        #expect(jura.id == PlaceSuggestion(title: "Jura", subtitle: "France").id)
    }
}
