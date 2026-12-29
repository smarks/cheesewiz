import Foundation
import Testing

@testable import CheeseWizCore

struct AttributeKindsTests {
    @Test func theBundledKindsAreTheFiveAttributesAndTagsInPageOrder() throws {
        let kinds = try AttributeKinds.bundled()
        #expect(kinds.all.map(\.key) == ["category", "region", "rennet", "milk", "texture", "tag"])
    }

    @Test func onlyRegionLooksPlacesUpAndOnlyTagsAreTyped() throws {
        let kinds = try AttributeKinds.bundled()
        #expect(kinds.all.filter(\.geocodes).map(\.key) == ["region"])
        #expect(kinds.all.filter { $0.entry == .typed }.map(\.key) == ["tag"])
    }

    @Test func everyBundledKindHasALabelOfItsOwn() throws {
        let labels = try AttributeKinds.bundled().all.map(\.label.key)
        #expect(labels.allSatisfy { !$0.isEmpty })
        #expect(Set(labels).count == labels.count)
    }

    @Test func aKindIsFoundByItsKeyAndAnUnknownKeyHasNone() throws {
        let kinds = try AttributeKinds.bundled()
        #expect(kinds.kind(forKey: "milk")?.key == "milk")
        // A later version of the app may sync values of a kind this one has not got.
        #expect(kinds.kind(forKey: "rind") == nil)
    }

    /// Starter keys and removal targets are built from kind keys with a dot and a slash.
    @Test(arguments: ["Milk", "milk.cow", "milk/cow", "milk source", ""])
    func aKeyThatIsNotPlainLowercaseLettersIsRefused(key: String) {
        #expect(throws: AttributeKindsError.malformedKey(key)) {
            try AttributeKinds(decoding: Self.file(keys: [key]))
        }
    }

    /// A value keyed `cheese.comte` would share its removal with the cheese of that key.
    @Test(arguments: ["cheese", "photo"])
    func aKeyThatNamesPagesOrPhotosIsRefused(key: String) {
        #expect(throws: AttributeKindsError.reservedKey(key)) {
            try AttributeKinds(decoding: Self.file(keys: ["milk", key]))
        }
    }

    @Test func aKeyUsedTwiceIsRefused() {
        #expect(throws: AttributeKindsError.repeatedKey("milk")) {
            try AttributeKinds(decoding: Self.file(keys: ["milk", "rennet", "milk"]))
        }
    }

    @Test func anEntryThatIsNeitherPickedNorTypedIsRefused() {
        let file = Data(
            #"""
            {"kinds": [{"key": "milk", "labelKey": "milk", "entry": "drawn", "geocodes": false}]}
            """#.utf8
        )
        #expect(throws: DecodingError.self) { try AttributeKinds(decoding: file) }
    }

    private static func file(keys: [String]) throws -> Data {
        let kinds = keys.map { key in
            ["key": key, "labelKey": "label", "entry": "picked", "geocodes": false] as [String: Any]
        }
        return try JSONSerialization.data(withJSONObject: ["kinds": kinds])
    }
}
