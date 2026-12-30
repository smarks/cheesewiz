import Foundation

/// The orders a gallery can be put in. A photo that lacks what it is ordered by comes last,
/// and among equals the last added comes first.
public enum PhotoOrder: CaseIterable, Sendable {
    /// By caption, A to Z.
    case name
    /// The latest first.
    case dateTaken
    /// By the name of the place, A to Z. Then the photos that have only the coordinates their
    /// file carried, from north to south, which at least keeps those of one place together.
    case place

    public func sorted(_ photos: [Photo]) -> [Photo] {
        let photos = LogOrder.newestFirst(photos, dated: \.createdDate)
        switch self {
        case .name: return ordered(photos, by: { folded($0.caption) }, <)
        case .dateTaken: return ordered(photos, by: \.takenOn, >)
        case .place:
            let fromTheNorth = ordered(photos, by: \.latitude, >)
            return ordered(fromTheNorth, by: { $0.placeName.flatMap(folded) }, <)
        }
    }

    /// Those that have the key, in its order, and then the others as they were.
    private func ordered<Key>(
        _ photos: [Photo], by key: (Photo) -> Key?, _ precedes: (Key, Key) -> Bool
    ) -> [Photo] {
        var keyed: [(key: Key, photo: Photo)] = []
        var others: [Photo] = []
        for photo in photos {
            if let key = key(photo) { keyed.append((key, photo)) } else { others.append(photo) }
        }
        return keyed.sorted { precedes($0.key, $1.key) }.map(\.photo) + others
    }

    /// As names are compared everywhere in the book. Nil for a text that shows nothing.
    private func folded(_ text: String) -> String? {
        TypedName(showing: text)?.folded
    }
}
