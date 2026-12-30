import MapKit

/// A region with a pin: what a map needs of an `AttributeValue`, held apart from the
/// record.
public struct MappedRegion: Identifiable, Hashable, Sendable {
    /// The value's record identifier.
    public let id: UUID
    public let name: String
    public let place: RegionPlace

    public var latitude: Double { place.latitude }
    public var longitude: Double { place.longitude }
    /// The side, in meters, of the square around the pin that holds the region.
    public var spanMeters: Double { place.spanMeters }

    public init(id: UUID, name: String, place: RegionPlace) {
        self.id = id
        self.name = name
        self.place = place
    }

    /// Nil for a value with no place, which a map cannot pin and names instead.
    public init?(_ value: AttributeValue) {
        guard let place = value.place else { return nil }
        self.init(id: value.recordIdentifier, name: value.name, place: place)
    }

    /// The regions whose pins a small map cannot part, those of one spot together: half the
    /// least a map shows from side to side is a pin's width on the lowest map of a page.
    public static func closeTogether(_ regions: [MappedRegion]) -> [[MappedRegion]] {
        var spots: [[MappedRegion]] = []
        for region in regions {
            if let spot = spots.firstIndex(where: { $0[0].isClose(to: region) }) {
                spots[spot].append(region)
            } else {
                spots.append([region])
            }
        }
        return spots.filter { $0.count > 1 }
    }

    private func isClose(to other: MappedRegion) -> Bool {
        let places = [self, other].map { region in
            MKMapPoint(CLLocationCoordinate2D(latitude: region.latitude, longitude: region.longitude))
        }
        return places[0].distance(to: places[1]) < MapFrame.shortestSideMeters / 2
    }
}
