import Foundation

@testable import CheeseWizCore

/// A small starter set in three versions, with photos, for the tests of seeding. Version
/// 1 has Comté, with two photos, and Chèvre, with none. Version 2 adds Gouda, with a
/// photo and a new value, and a first photo for Chèvre. Version 3 adds only a third
/// photo for Comté, listed last.
enum StarterFixture {
    private static func entries(_ all: [[String: Any]], upTo version: Int) -> [[String: Any]] {
        all.filter { ($0["since"] as? Int ?? 0) <= version }
    }

    static func setData(upTo version: Int) throws -> Data {
        let values: [[String: Any]] = [
            ["key": "milk.cow", "kind": "milk", "name": "Cow", "since": 1],
            ["key": "milk.goat", "kind": "milk", "name": "Goat", "since": 1],
            [
                "key": "region.jura", "kind": "region", "name": "Jura, France",
                "latitude": 46.7, "longitude": 5.9, "spanMeters": 120_000, "since": 1,
            ],
            ["key": "texture.firm", "kind": "texture", "name": "Firm", "since": 2],
        ]
        let cheeses: [[String: Any]] = [
            [
                "key": "cheese.comte", "name": "Comté", "about": "Cooked and pressed.",
                "values": ["milk.cow", "region.jura"], "since": 1,
            ],
            [
                "key": "cheese.chevre", "name": "Chèvre", "about": "Fresh goat's cheese.",
                "values": ["milk.goat"], "since": 1,
            ],
            [
                "key": "cheese.gouda", "name": "Gouda", "about": "Washed curd.",
                "values": ["milk.cow", "texture.firm"], "since": 2,
            ],
        ]
        return try JSONSerialization.data(withJSONObject: [
            "version": version,
            "values": entries(values, upTo: version),
            "cheeses": entries(cheeses, upTo: version),
        ])
    }

    static func photosData(upTo version: Int) throws -> Data {
        func photo(_ name: String, of cheese: String, since: Int) -> [String: Any] {
            [
                "key": "photo.\(name)", "cheese": "cheese.\(cheese)", "file": "\(name).jpg",
                "caption": "Caption of \(name).", "author": "Author of \(name)",
                "license": "CC BY 4.0",
                "licenseLink": "https://licenses.example/by/4.0",
                "sourceURL": "https://photos.example/\(name)",
                "changes": "Resized.", "since": since,
            ]
        }
        let photos = [
            photo("comte-1", of: "comte", since: 1),
            photo("gouda-1", of: "gouda", since: 2),
            photo("comte-2", of: "comte", since: 1),
            photo("chevre-1", of: "chevre", since: 2),
            photo("comte-3", of: "comte", since: 3),
        ]
        return try JSONSerialization.data(withJSONObject: ["photos": entries(photos, upTo: version)])
    }

    /// The image a file holds, here its own name.
    static func image(_ file: String) -> Data {
        Data(file.utf8)
    }

    static func thumbnail(of image: Data) -> Data {
        Data("thumbnail of ".utf8) + image
    }

    static func set(upTo version: Int = 1) throws -> StarterSet {
        try StarterSet(decoding: setData(upTo: version), kinds: .bundled())
    }

    /// The set and its photos up to a version. The images are read by `image`, which a
    /// test replaces to make a file unreadable.
    static func content(
        upTo version: Int = 1,
        image: @escaping (String) throws -> Data = StarterFixture.image
    ) throws -> StarterContent {
        let photos = try StarterPhotos(
            decoding: photosData(upTo: version),
            image: image,
            thumbnail: thumbnail(of:)
        )
        return try StarterContent(set: set(upTo: version), photos: photos)
    }

    /// The set up to a version, with no photos.
    static func contentWithoutPhotos(upTo version: Int = 1) throws -> StarterContent {
        try StarterContent(set: set(upTo: version), photos: .none)
    }
}
