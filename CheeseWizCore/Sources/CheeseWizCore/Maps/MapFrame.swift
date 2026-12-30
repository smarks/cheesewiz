import Foundation

/// A box of the globe: its middle, and how far it reaches from side to side, in degrees.
/// It is what a map shows, and what a place lookup finds a region to lie in. A box that
/// reaches past the 180th meridian goes on beyond it.
public struct MapFrame: Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public let latitudeDelta: Double
    public let longitudeDelta: Double

    public init(latitude: Double, longitude: Double, latitudeDelta: Double, longitudeDelta: Double) {
        self.latitude = latitude
        self.longitude = longitude
        self.latitudeDelta = latitudeDelta
        self.longitudeDelta = longitudeDelta
    }

    /// The lands people live in, for a map with nothing to pin.
    public static let world = MapFrame(
        latitude: 7.5,
        longitude: 0,
        latitudeDelta: 135,
        longitudeDelta: 360
    )

    /// The least a map shows from side to side. Closer in, a village fills the map and
    /// nothing on it says what country it is in.
    static let shortestSideMeters = 20_000.0

    /// The smallest box that holds the square of every region, and the world when there
    /// are none.
    public init(holding regions: [MappedRegion]) {
        self.init(holdingBoxes: regions.map(\.place.square))
    }

    /// The smallest box that holds the pin of every region, however much of the region is
    /// outside it.
    public init(holdingPinsOf regions: [MappedRegion]) {
        self.init(
            holdingBoxes: regions.map { region in
                MapFrame(
                    latitude: region.latitude,
                    longitude: region.longitude,
                    latitudeDelta: 0,
                    longitudeDelta: 0
                )
            }
        )
    }

    private init(holdingBoxes boxes: [MapFrame]) {
        guard let south = boxes.map(\.south).min(), let north = boxes.map(\.north).max() else {
            self = .world
            return
        }
        let height = max(north - south, Self.shortestSideMeters / RegionPlace.metersInADegree)
        // Kept off the poles, past which there is nothing to show.
        let farthest = 90 - height / 2
        let middle = min(max((south + north) / 2, -farthest), farthest)
        let arc = Self.shortestArc(holding: boxes)
        let shortestWidth = Self.shortestSideMeters / RegionPlace.metersInADegreeOfLongitude(at: middle)
        self.init(
            latitude: middle,
            longitude: (arc.west + arc.width / 2).remainder(dividingBy: 360),
            latitudeDelta: height,
            longitudeDelta: min(max(arc.width, shortestWidth), 360)
        )
    }

    public var south: Double { max(latitude - latitudeDelta / 2, -90) }
    public var north: Double { min(latitude + latitudeDelta / 2, 90) }
    /// Between -180 and 180, wherever the box ends.
    private var west: Double { (longitude - longitudeDelta / 2).remainder(dividingBy: 360) }
    private var east: Double { west + longitudeDelta }

    /// The shortest stretch of a parallel that holds every box from west to east: the
    /// whole circle, less the widest gap between them.
    private static func shortestArc(holding boxes: [MapFrame]) -> (west: Double, width: Double) {
        var start = -180.0
        var widestGap = 0.0
        // How far the easternmost end comes round the circle, over the first boxes.
        var reached = (boxes.map(\.east).max() ?? 0) - 360
        for box in boxes.sorted(by: { $0.west < $1.west }) {
            if box.west - reached > widestGap {
                widestGap = box.west - reached
                start = box.west
            }
            reached = max(reached, box.east)
        }
        return (start, 360 - widestGap)
    }
}

extension RegionPlace {
    /// A place as a lookup finds it: a point, and the box the region lies in, which need
    /// not have the point in its middle. The span is the side of the smallest square
    /// around the point that holds the box, measured as the starter regions' are.
    public init(latitude: Double, longitude: Double, holding box: MapFrame) throws {
        let up = abs(box.latitude - latitude) + box.latitudeDelta / 2
        let across =
            abs((box.longitude - longitude).remainder(dividingBy: 360)) + box.longitudeDelta / 2
        let reach = max(
            up * Self.metersInADegree,
            across * Self.metersInADegreeOfLongitude(at: latitude)
        )
        try self.init(
            latitude: latitude,
            longitude: longitude,
            spanMeters: min(2 * reach, Self.longestSpanMeters)
        )
    }

    /// The square around the pin that holds the region. Near a pole it can take in the
    /// whole circle of longitudes.
    var square: MapFrame {
        MapFrame(
            latitude: latitude,
            longitude: longitude,
            latitudeDelta: spanMeters / Self.metersInADegree,
            longitudeDelta: min(spanMeters / Self.metersInADegreeOfLongitude(at: latitude), 360)
        )
    }

    static let metersInADegree = longestSpanMeters / 360

    static func metersInADegreeOfLongitude(at latitude: Double) -> Double {
        metersInADegree * cos(latitude * .pi / 180)
    }
}
