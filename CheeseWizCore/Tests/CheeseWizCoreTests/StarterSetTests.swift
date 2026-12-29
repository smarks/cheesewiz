import Foundation
import Testing

@testable import CheeseWizCore

/// The starter file that ships with the app, and the rules its reader holds any such
/// file to.
struct StarterSetTests {
    let kinds: AttributeKinds

    init() throws {
        kinds = try AttributeKinds.bundled()
    }

    // MARK: The bundled file

    /// The file as plain JSON, so that these tests do not lean on the reader they check.
    struct BundledFile {
        let values: [[String: Any]]
        let cheeses: [[String: Any]]

        init() throws {
            let data = try CheeseWizCore.BundledFile.data(named: "StarterSet.json")
            let file = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            values = try #require(file["values"] as? [[String: Any]])
            cheeses = try #require(file["cheeses"] as? [[String: Any]])
        }

        func keys(_ entries: [[String: Any]]) -> [String] {
            entries.compactMap { $0["key"] as? String }
        }
    }

    @Test func theBundledSetReadsAsFortyCheesesAndTheirValues() throws {
        let set = try StarterSet.bundled()
        #expect(set.version == 1)
        #expect(set.cheeses.count == 40)
        #expect(set.values.count == 62)
        #expect(set.cheeses.allSatisfy { $0.since == 1 })
        #expect(set.values.allSatisfy { $0.since == 1 })
    }

    @Test func everyBundledKeyIsWellFormedAndUsedOnce() throws {
        let file = try BundledFile()
        let keys = file.keys(file.values) + file.keys(file.cheeses)
        #expect(keys.count == 102)
        #expect(Set(keys).count == keys.count)
        for key in keys {
            #expect(key.wholeMatch(of: /[a-z]+\.[a-z0-9-]+/) != nil, "\(key)")
        }
        #expect(file.keys(file.cheeses).allSatisfy { $0.hasPrefix("cheese.") })
    }

    @Test func everyBundledValueIsOfAKindTheAppKnowsAndKeyedByIt() throws {
        for value in try BundledFile().values {
            let key = try #require(value["key"] as? String)
            let kind = try #require(value["kind"] as? String)
            #expect(kinds.kind(forKey: kind) != nil, "\(key)")
            #expect(key.hasPrefix(kind + "."), "\(key)")
        }
    }

    @Test func everyValueABundledCheeseNamesIsInTheFileAndNamedOnce() throws {
        let file = try BundledFile()
        let known = Set(file.keys(file.values))
        for cheese in file.cheeses {
            let named = try #require(cheese["values"] as? [String])
            #expect(Set(named).isSubset(of: known), "\(cheese["key"] ?? "")")
            #expect(Set(named).count == named.count, "\(cheese["key"] ?? "")")
        }
    }

    @Test func everyBundledRegionHasAPlaceOnTheMap() throws {
        let regions = try BundledFile().values.filter { $0["kind"] as? String == "region" }
        #expect(regions.count == 38)
        for region in regions {
            let key = try #require(region["key"] as? String)
            let latitude = try #require(region["latitude"] as? Double, "\(key)")
            let longitude = try #require(region["longitude"] as? Double, "\(key)")
            let span = try #require(region["spanMeters"] as? Double, "\(key)")
            #expect(throws: Never.self, "\(key)") {
                try RegionPlace(latitude: latitude, longitude: longitude, spanMeters: span)
            }
        }
    }

    // The reader takes more than the bundled file may hold: it only ever reads our own
    // file, so what that file must keep to is checked here, on the file.

    @Test func everyBundledNameIsOnOneLineAndShowsSomething() throws {
        let file = try BundledFile()
        for entry in file.values + file.cheeses {
            let key = try #require(entry["key"] as? String)
            let name = try #require(entry["name"] as? String, "\(key)")
            #expect(TypedName(showing: name)?.text == name, "\(key)")
        }
    }

    /// A place is all three of its numbers. The reader refuses a part of one, and with it
    /// the whole starter set.
    @Test func noBundledValueHasPartOfAPlace() throws {
        let numbers = ["latitude", "longitude", "spanMeters"]
        for value in try BundledFile().values {
            let held = numbers.filter { value[$0] != nil }
            #expect(held.isEmpty || held == numbers, "\(value["key"] ?? "")")
        }
    }

    /// A cheese that named a value of a later version would bring the value into the
    /// book with it, and that later version would then make the value a second time.
    @Test func noBundledCheeseIsOlderThanAValueItNames() throws {
        let file = try BundledFile()
        var sinceOfValue: [String: Int] = [:]
        for value in file.values {
            sinceOfValue[try #require(value["key"] as? String)] = try #require(value["since"] as? Int)
        }
        for cheese in file.cheeses {
            let key = try #require(cheese["key"] as? String)
            let since = try #require(cheese["since"] as? Int, "\(key)")
            for named in try #require(cheese["values"] as? [String], "\(key)") {
                #expect(try #require(sinceOfValue[named], "\(key)") <= since, "\(key) names \(named)")
            }
        }
    }

    /// The design: no tags ship with the starter cheeses.
    @Test func theBundledFileHasNoTags() throws {
        let file = try BundledFile()
        #expect(!file.values.contains { $0["kind"] as? String == "tag" })
        #expect(file.keys(file.values).allSatisfy { !$0.hasPrefix("tag.") })
    }

    /// The design promises each starter cheese its attributes, a pinned region and a
    /// description.
    @Test func everyBundledCheeseHasItsTextAndAValueOfEachPickedKind() throws {
        let picked = Set(kinds.all.filter { $0.entry == .picked }.map(\.key))
        for cheese in try StarterSet.bundled().cheeses {
            #expect(!cheese.name.isEmpty, "\(cheese.id)")
            #expect(!cheese.about.isEmpty, "\(cheese.id)")
            #expect(Set(cheese.values.map(\.key.kind)) == picked, "\(cheese.id)")
        }
    }

    /// Two values of one kind with one folded name are duplicates, and the pass would
    /// fold one starter value into the other.
    @Test func noTwoBundledNamesFoldToTheSame() throws {
        let set = try StarterSet.bundled()
        let values = set.values.map { "\($0.key.kind) \(NameFolding.fold($0.name))" }
        let cheeses = set.cheeses.map { NameFolding.fold($0.name) }
        #expect(Set(values).count == values.count)
        #expect(Set(cheeses).count == cheeses.count)
    }

    // MARK: The reader's rules

    private static let cow = #"{"key": "milk.cow", "kind": "milk", "name": "Cow", "since": 1}"#
    private static let comte =
        #"{"key": "cheese.comte", "name": "Comté", "about": "", "values": ["milk.cow"], "since": 1}"#

    private func set(version: Int = 1, values: [String], cheeses: [String]) throws -> StarterSet {
        let file = """
            {"version": \(version), "values": [\(values.joined(separator: ","))],
             "cheeses": [\(cheeses.joined(separator: ","))]}
            """
        return try StarterSet(decoding: Data(file.utf8), kinds: kinds)
    }

    @Test func aFileThatKeepsTheRulesIsRead() throws {
        let read = try set(values: [Self.cow], cheeses: [Self.comte])
        #expect(read.values.map(\.key.text) == ["milk.cow"])
        #expect(read.cheeses.map(\.name) == ["Comté"])
        #expect(read.cheeses[0].values == read.values)
        #expect(read.cheeses[0].id == "cheese.comte")
    }

    @Test(arguments: [0, -1])
    func aFileVersionBelowOneIsRefused(version: Int) {
        #expect(throws: StarterSetError.versionOutOfRange(version)) {
            try set(version: version, values: [], cheeses: [])
        }
    }

    @Test(arguments: [0, 3])
    func anEntryDatedOutsideTheFilesVersionsIsRefused(since: Int) {
        let goat = #"{"key": "milk.goat", "kind": "milk", "name": "Goat", "since": \#(since)}"#
        #expect(throws: StarterSetError.sinceOutOfRange(key: "milk.goat", since: since)) {
            try set(version: 2, values: [goat], cheeses: [])
        }
        let brie = #"{"key": "cheese.brie", "name": "Brie", "about": "", "values": [], "since": \#(since)}"#
        #expect(throws: StarterSetError.sinceOutOfRange(key: "cheese.brie", since: since)) {
            try set(version: 2, values: [], cheeses: [brie])
        }
    }

    @Test func anEntryOfTheFilesLatestVersionIsRead() throws {
        let goat = #"{"key": "milk.goat", "kind": "milk", "name": "Goat", "since": 2}"#
        #expect(try set(version: 2, values: [goat], cheeses: []).values.map(\.since) == [2])
    }

    @Test func aKeyUsedTwiceIsRefused() {
        #expect(throws: StarterSetError.repeatedKey("milk.cow")) {
            try set(values: [Self.cow, Self.cow], cheeses: [])
        }
        #expect(throws: StarterSetError.repeatedKey("cheese.comte")) {
            try set(values: [Self.cow], cheeses: [Self.comte, Self.comte])
        }
    }

    @Test(arguments: ["Milk.cow", "milk", "milk.cow/x", "milk.", ""])
    func aMalformedKeyIsRefused(key: String) {
        let value = #"{"key": "\#(key)", "kind": "milk", "name": "Cow", "since": 1}"#
        #expect(throws: StarterKeyError.malformed(key)) { try set(values: [value], cheeses: []) }
        let cheese = #"{"key": "\#(key)", "name": "Comté", "about": "", "values": [], "since": 1}"#
        #expect(throws: StarterKeyError.malformed(key)) { try set(values: [], cheeses: [cheese]) }
    }

    @Test func aValueWhoseKindIsNotItsKeysIsRefused() {
        let value = #"{"key": "milk.cow", "kind": "rennet", "name": "Cow", "since": 1}"#
        #expect(throws: StarterSetError.kindDisagreesWithKey(key: "milk.cow", kind: "rennet")) {
            try set(values: [value], cheeses: [])
        }
    }

    @Test(arguments: ["smell", "cheese", "photo"])
    func aValueOfAKindTheAppDoesNotKnowIsRefused(kind: String) {
        let value = #"{"key": "\#(kind).strong", "kind": "\#(kind)", "name": "Strong", "since": 1}"#
        #expect(throws: StarterSetError.unknownKind(key: "\(kind).strong")) {
            try set(values: [value], cheeses: [])
        }
    }

    @Test(arguments: [
        #""latitude": 46.7, "longitude": 5.9,"#,
        #""latitude": 46.7, "spanMeters": 120000,"#,
        #""longitude": 5.9, "spanMeters": 120000,"#,
        "",
    ])
    func aRegionWithoutItsWholePlaceIsRefused(place: String) {
        let region = #"{"key": "region.jura", "kind": "region", "name": "Jura", \#(place) "since": 1}"#
        #expect(throws: StarterSetError.placeMissing(key: "region.jura")) {
            try set(values: [region], cheeses: [])
        }
    }

    /// The rule `Book.setPlace` keeps: only a kind the map pins has a place.
    @Test(arguments: [
        #""latitude": 46.7, "longitude": 5.9, "spanMeters": 120000,"#,
        #""latitude": 46.7,"#,
        #""spanMeters": 120000,"#,
    ])
    func aPlaceOnAValueOfAKindTheMapDoesNotPinIsRefused(place: String) {
        let milk = #"{"key": "milk.cow", "kind": "milk", "name": "Cow", \#(place) "since": 1}"#
        #expect(throws: StarterSetError.placeOnKindWithoutPlaces(key: "milk.cow")) {
            try set(values: [milk], cheeses: [])
        }
    }

    @Test(arguments: [
        #""latitude": 946.7, "longitude": 5.9, "spanMeters": 120000,"#,
        #""latitude": 46.7, "longitude": 181, "spanMeters": 120000,"#,
        #""latitude": 46.7, "longitude": 5.9, "spanMeters": -5,"#,
        #""latitude": 46.7, "longitude": 5.9, "spanMeters": 0,"#,
    ])
    func aRegionWithNumbersNoMapCanShowIsRefused(place: String) {
        let region = #"{"key": "region.jura", "kind": "region", "name": "Jura", \#(place) "since": 1}"#
        #expect(throws: StarterSetError.placeOutOfRange(key: "region.jura")) {
            try set(values: [region], cheeses: [])
        }
    }

    @Test func aRegionsPlaceIsRead() throws {
        let region = """
            {"key": "region.jura", "kind": "region", "name": "Jura",
             "latitude": 46.7, "longitude": 5.9, "spanMeters": 120000, "since": 1}
            """
        let value = try #require(try set(values: [region], cheeses: []).values.first)
        #expect(try value.place == RegionPlace(latitude: 46.7, longitude: 5.9, spanMeters: 120_000))
    }

    @Test func aCheeseKeyedAsSomethingElseIsRefused() {
        let cheese = #"{"key": "milk.comte", "name": "Comté", "about": "", "values": [], "since": 1}"#
        #expect(throws: StarterKeyError.wrongKind("milk.comte", expected: "cheese")) {
            try set(values: [], cheeses: [cheese])
        }
    }

    @Test func aCheeseTickedWithAValueTheFileLacksIsRefused() {
        #expect(throws: StarterSetError.unknownValue(cheese: "cheese.comte", value: "milk.cow")) {
            try set(values: [], cheeses: [Self.comte])
        }
    }

    @Test func aCheeseTickedTwiceWithOneValueIsRefused() {
        let cheese =
            #"{"key": "cheese.comte", "name": "Comté", "about": "", "values": ["milk.cow", "milk.cow"], "since": 1}"#
        #expect(throws: StarterSetError.repeatedValue(cheese: "cheese.comte", value: "milk.cow")) {
            try set(values: [Self.cow], cheeses: [cheese])
        }
    }

    @Test func aFileThatIsNotInThePackageIsReportedByName() {
        #expect(throws: BundledFileError.notFound("NoSuchFile.json")) {
            try CheeseWizCore.BundledFile.data(named: "NoSuchFile.json")
        }
    }

    // MARK: The photo list

    private func photos(_ entries: [String]) throws -> StarterPhotos {
        try StarterPhotos(
            decoding: Data(#"{"photos": [\#(entries.joined(separator: ","))]}"#.utf8),
            image: StarterFixture.image,
            thumbnail: StarterFixture.thumbnail(of:)
        )
    }

    private func photo(_ key: String, of cheese: String = "cheese.comte", since: Int = 1) -> String {
        """
        {"key": "\(key)", "cheese": "\(cheese)", "file": "one.jpg", "caption": "", "author": "",
         "license": "CC0", "licenseLink": "https://licenses.example/zero",
         "sourceURL": "https://photos.example/one", "changes": "", "since": \(since)}
        """
    }

    @Test func thePhotoListIsReadInItsOwnOrder() throws {
        let content = try StarterFixture.content(upTo: 2)
        #expect(content.photos.entries.map(\.key.text) == [
            "photo.comte-1", "photo.gouda-1", "photo.comte-2", "photo.chevre-1",
        ])
        let comte = try #require(content.set.cheeses.first { $0.id == "cheese.comte" })
        #expect(content.photos(of: comte).map(\.file) == ["comte-1.jpg", "comte-2.jpg"])
        #expect(try StarterContent(set: content.set, photos: .none).photos(of: comte).isEmpty)
    }

    @Test func aPhotoKeyUsedTwiceIsRefused() {
        #expect(throws: StarterSetError.repeatedKey("photo.comte-1")) {
            try photos([photo("photo.comte-1"), photo("photo.comte-1")])
        }
    }

    @Test func aPhotoOrItsCheeseKeyedAsSomethingElseIsRefused() {
        #expect(throws: StarterKeyError.wrongKind("cheese.comte", expected: "photo")) {
            try photos([photo("cheese.comte")])
        }
        #expect(throws: StarterKeyError.wrongKind("milk.cow", expected: "cheese")) {
            try photos([photo("photo.comte-1", of: "milk.cow")])
        }
    }

    @Test func aPhotoOfACheeseTheSetLacksIsRefused() throws {
        let set = try StarterFixture.set()
        let stray = try photos([photo("photo.brie-1", of: "cheese.brie")])
        #expect(throws: StarterSetError.unknownCheese(photo: "photo.brie-1", cheese: "cheese.brie")) {
            try StarterContent(set: set, photos: stray)
        }
    }

    @Test(arguments: [0, 2])
    func aPhotoDatedOutsideTheSetsVersionsIsRefused(since: Int) throws {
        let set = try StarterFixture.set()
        let dated = try photos([photo("photo.comte-1", since: since)])
        #expect(throws: StarterSetError.sinceOutOfRange(key: "photo.comte-1", since: since)) {
            try StarterContent(set: set, photos: dated)
        }
    }
}
