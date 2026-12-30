/// What the Atlas makes of Contents grouped by region: the pins, and what no pin can show
/// and the Atlas says in words.
public struct Atlas: Hashable, Sendable {
    public let pins: [AtlasPin]
    /// The names of the regions that have cheeses to show and no place on the map.
    public let unplaced: [String]
    /// How many of the cheeses to show have no region at all.
    public let cheesesWithoutRegion: Int

    public init(_ groups: [ContentsGroup]) {
        pins = groups.compactMap(AtlasPin.init)
        unplaced = groups.compactMap { group in
            guard case .value(let value) = group.heading, value.place == nil else { return nil }
            return value.name
        }
        cheesesWithoutRegion = groups.first { $0.heading == .none }?.rows.count ?? 0
    }
}
