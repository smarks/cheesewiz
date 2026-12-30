import MapKit

/// The regions one pin stands for: a region alone, or several whose own pins would touch at
/// the scale of the map.
public struct PinGroup: Identifiable, Hashable, Sendable {
    /// In the order they were given.
    public let regions: [MappedRegion]
    /// The middle of the regions' own pins on the flat map.
    public let latitude: Double
    public let longitude: Double

    public var id: [UUID] { regions.map(\.id) }

    /// Joins the two nearest pins as long as any two touch, so that none of those left do.
    /// - Parameters:
    ///   - pointsAcrossTheEarth: The scale: how wide the whole earth would be on the map.
    ///   - pinSize: How wide a pin is, in the same points.
    public static func groups(
        of regions: [MappedRegion],
        pointsAcrossTheEarth: Double,
        pinSize: Double
    ) -> [PinGroup] {
        let scale = pointsAcrossTheEarth / MKMapRect.world.width
        var pins = regions.enumerated().map { index, region in
            let point = MKMapPoint(
                CLLocationCoordinate2D(latitude: region.latitude, longitude: region.longitude)
            )
            return Pin(members: [index], across: point.x * scale, down: point.y * scale)
        }
        while let nearest = nearestPair(of: pins, around: pointsAcrossTheEarth),
            nearest.distance < pinSize
        {
            let joined = pins.remove(at: nearest.second)
            pins[nearest.first].join(joined, around: pointsAcrossTheEarth)
        }
        return pins.map { pin in
            let middle = MKMapPoint(x: pin.across / scale, y: pin.down / scale).coordinate
            return PinGroup(
                regions: pin.members.sorted().map { regions[$0] },
                latitude: middle.latitude,
                longitude: middle.longitude
            )
        }
    }

    /// A pin while they are being joined: the places of its regions in the list, and where
    /// it is on the map.
    private struct Pin {
        var members: [Int]
        var across: Double
        var down: Double

        /// The short way round the earth.
        func steps(to other: Pin, around earth: Double) -> (across: Double, down: Double) {
            ((other.across - across).remainder(dividingBy: earth), other.down - down)
        }

        mutating func join(_ other: Pin, around earth: Double) {
            let steps = steps(to: other, around: earth)
            members += other.members
            let share = Double(other.members.count) / Double(members.count)
            across += steps.across * share
            down += steps.down * share
        }
    }

    /// Of two pairs equally near, the one that was given first. `second` is after `first`.
    private static func nearestPair(
        of pins: [Pin],
        around earth: Double
    ) -> (first: Int, second: Int, distance: Double)? {
        var nearest: (first: Int, second: Int, distance: Double)?
        for first in pins.indices {
            for second in pins.indices.dropFirst(first + 1) {
                let steps = pins[first].steps(to: pins[second], around: earth)
                let distance = hypot(steps.across, steps.down)
                if distance < nearest?.distance ?? .infinity {
                    nearest = (first, second, distance)
                }
            }
        }
        return nearest
    }
}
