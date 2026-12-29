import Foundation

/// The starter photos: the list in `StarterPhotos.json`, and the two things seeding needs
/// to turn an entry into a photo.
public struct StarterPhotos {
    let entries: [StarterPhoto]
    /// Reads the full-size image an entry names by its file.
    let image: (String) throws -> Data
    /// Makes the thumbnail a photo's record keeps from its full-size image.
    let thumbnail: (Data) throws -> Data

    /// No starter photos: the cheeses are seeded without pictures.
    public static var none: StarterPhotos {
        StarterPhotos(entries: [], image: BundledFile.data(named:), thumbnail: { $0 })
    }

    /// The photos that ship with the app. The app hands in how a thumbnail is made, so
    /// that it is made in one place: the code that imports the reader's own photos.
    public static func bundled(
        thumbnail: @escaping (Data) throws -> Data
    ) throws -> StarterPhotos {
        try StarterPhotos(
            decoding: BundledFile.data(named: "StarterPhotos.json"),
            image: BundledFile.data(named:),
            thumbnail: thumbnail
        )
    }

    init(
        decoding data: Data,
        image: @escaping (String) throws -> Data,
        thumbnail: @escaping (Data) throws -> Data
    ) throws {
        let entries = try JSONDecoder().decode(File.self, from: data).photos
        var seen = Set<StarterKey>()
        for entry in entries {
            try entry.key.require(kind: StarterKey.photoKind)
            try entry.cheese.require(kind: StarterKey.cheeseKind)
            guard seen.insert(entry.key).inserted else {
                throw StarterSetError.repeatedKey(entry.key.text)
            }
        }
        self.init(entries: entries, image: image, thumbnail: thumbnail)
    }

    private init(
        entries: [StarterPhoto],
        image: @escaping (String) throws -> Data,
        thumbnail: @escaping (Data) throws -> Data
    ) {
        self.entries = entries
        self.image = image
        self.thumbnail = thumbnail
    }

    private struct File: Decodable {
        let photos: [StarterPhoto]
    }
}

/// One starter photo: where its image is, the cheese it shows, and what its license asks
/// the app to state. The first listed for a cheese is that cheese's default picture.
struct StarterPhoto: Decodable {
    let key: StarterKey
    let cheese: StarterKey
    let file: String
    let caption: String
    let author: String
    let license: String
    let licenseLink: URL
    let sourceURL: URL
    let changes: String
    let since: Int
}

/// Everything seeding puts in a book: the starter cheeses and their photos.
public struct StarterContent {
    let set: StarterSet
    let photos: StarterPhotos
    private let photosOfCheeses: [StarterKey: [StarterPhoto]]

    public init(set: StarterSet, photos: StarterPhotos) throws {
        let cheeses = Set(set.cheeses.map(\.key))
        for photo in photos.entries {
            guard cheeses.contains(photo.cheese) else {
                throw StarterSetError.unknownCheese(
                    photo: photo.key.text,
                    cheese: photo.cheese.text
                )
            }
            try StarterSet.require(since: photo.since, of: photo.key, upTo: set.version)
        }
        self.set = set
        self.photos = photos
        photosOfCheeses = Dictionary(grouping: photos.entries, by: \.cheese)
    }

    /// A cheese's photos, in the order the list gives them. Some cheeses have none.
    func photos(of cheese: StarterCheese) -> [StarterPhoto] {
        photosOfCheeses[cheese.key] ?? []
    }
}
