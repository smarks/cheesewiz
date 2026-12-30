import Foundation

/// A pin of the Atlas: a region, and the cheeses that come from it.
public struct AtlasPin: Identifiable, Hashable, Sendable {
    public let region: MappedRegion
    /// In page order.
    public let cheeses: [AtlasCheese]

    /// The region's.
    public var id: UUID { region.id }

    public init(region: MappedRegion, cheeses: [AtlasCheese]) {
        self.region = region
        self.cheeses = cheeses
    }

    /// The pin for one heading of Contents grouped by region. Nil for a region with no
    /// place, and for the heading of the cheeses with no region: `Atlas` names those.
    public init?(_ group: ContentsGroup) {
        guard case .value(let value) = group.heading, let region = MappedRegion(value) else {
            return nil
        }
        self.init(
            region: region,
            cheeses: group.rows.map {
                AtlasCheese(id: $0.cheese.recordIdentifier, name: $0.cheese.name)
            }
        )
    }
}

/// A cheese as the Atlas lists it.
public struct AtlasCheese: Identifiable, Hashable, Sendable {
    /// The cheese's record identifier.
    public let id: UUID
    /// Empty while the cheese has no name.
    public let name: String

    public init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}
