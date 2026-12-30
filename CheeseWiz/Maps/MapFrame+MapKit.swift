import CheeseWizCore
import MapKit
import SwiftUI

/// How far the pins of a map are kept from its edges, in points.
struct MapInsets: Hashable {
    var top: CGFloat
    var bottom: CGFloat
    var side: CGFloat

    /// Half a pin all round, so that a pin is whole wherever it stands.
    static let pins = MapInsets(
        top: FittedRegions.pinSize / 2,
        bottom: FittedRegions.pinSize / 2,
        side: FittedRegions.pinSize / 2
    )

    /// How much of the top of a map its buttons can cover: Show all regions in one corner,
    /// and in the other the button a page lays over the map to enlarge it.
    static let corners: CGFloat = 48

    /// The same, with every pin whole under the buttons in the corners.
    var clearOfTheCorners: MapInsets {
        var insets = self
        insets.top = max(top, Self.corners + FittedRegions.pinSize / 2)
        return insets
    }

    /// Of the map of a cheese's page, which has a button in a corner from the start. Where
    /// the pins carry their names, they are far enough from the lower edge for the tallest
    /// name to stand under any of them.
    static func ofPage(tallestName: CGFloat?) -> MapInsets {
        var insets = pins.clearOfTheCorners
        if let tallestName { insets.bottom += tallestName + 2 * PinNames.gap }
        return insets
    }

    /// The same for a map that has gone closer to the regions of a pin. Where the pins
    /// carry their names, the tallest can then stand over any of them too: of two pins the
    /// lower has its name under it and the upper over it, however they lie, so that pins
    /// which were joined for want of room for their names have them once they are parted.
    func closer(tallestName: CGFloat?) -> MapInsets {
        var insets = clearOfTheCorners
        if let tallestName { insets.top += tallestName + PinNames.gap }
        return insets
    }

    /// The room that is left in a view of this size.
    func room(in size: CGSize) -> CGSize {
        CGSize(width: size.width - 2 * side, height: size.height - top - bottom)
    }
}

extension MapFrame {
    init(_ region: MKCoordinateRegion) {
        self.init(
            latitude: region.center.latitude,
            longitude: region.center.longitude,
            latitudeDelta: region.span.latitudeDelta,
            longitudeDelta: region.span.longitudeDelta
        )
    }

    var center: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// The same box on MapKit's flat map, which stops at 85 degrees north and south. A
    /// `MKCoordinateRegion` would be centered by its degrees, and cut one end off: on a
    /// flat map a degree is longer the nearer it is to a pole.
    var mapRect: MKMapRect {
        let world = MKMapRect.world
        let width = longitudeDelta / 360 * world.width
        let top = distanceDown(to: north)
        return MKMapRect(
            x: MKMapPoint(center).x - width / 2,
            y: top,
            width: width,
            height: distanceDown(to: south) - top
        )
    }

    /// The part of the flat map that fills a view of this size, with the box as large as the
    /// room inside the insets holds, and in the middle of that room.
    func mapRect(filling size: CGSize, insets: MapInsets) -> MKMapRect {
        let box = mapRect
        let room = insets.room(in: size)
        guard room.width > 0, room.height > 0 else { return box }
        return MKMapRect(
            around: MKMapPoint(x: box.midX, y: box.midY),
            in: size,
            insets: insets,
            mapPointsToAPoint: max(box.width / room.width, box.height / room.height)
        )
    }

    private func distanceDown(to latitude: Double) -> Double {
        let point = MKMapPoint(CLLocationCoordinate2D(latitude: latitude, longitude: 0))
        return min(max(point.y, MKMapRect.world.minY), MKMapRect.world.maxY)
    }
}

extension MappedRegion {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension PinGroup {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension MKMapRect {
    /// What a view of this size shows at this scale, with a point of the flat map in the
    /// middle of the room inside the insets.
    init(
        around middle: MKMapPoint,
        in size: CGSize,
        insets: MapInsets,
        mapPointsToAPoint scale: Double
    ) {
        let room = insets.room(in: size)
        self.init(
            x: middle.x - scale * (insets.side + room.width / 2),
            y: middle.y - scale * (insets.top + room.height / 2),
            width: scale * size.width,
            height: scale * size.height
        )
    }

    /// How wide the whole earth is, in points, where this part of it is as wide as a view.
    func pointsAcrossTheEarth(inViewOfWidth width: CGFloat) -> Double {
        width / self.width * MKMapRect.world.width
    }

    /// Moved off the northern or southern edge of the flat map, where there is nothing to
    /// see. East and west have no edge.
    var keptOnTheMap: MKMapRect {
        let farthest = max(MKMapRect.world.height - height, 0)
        return offsetBy(dx: 0, dy: min(max(minY, 0), farthest) - minY)
    }

    /// Where a place is in a view this wide that shows this part of the flat map. East and
    /// west have no edge, so the place is told the short way round from the middle.
    func place(of coordinate: CLLocationCoordinate2D, inViewOfWidth width: CGFloat) -> CGPoint {
        let point = MKMapPoint(coordinate)
        let pointsToAMapPoint = width / self.width
        let east = (point.x - midX).remainder(dividingBy: MKMapRect.world.width)
        return CGPoint(
            x: width / 2 + east * pointsToAMapPoint,
            y: (point.y - minY) * pointsToAMapPoint
        )
    }
}

/// A map is told what to show by its camera. Told the same by a rectangle, it stops at
/// about 1,000 points to the earth, so that a small map of two regions far apart shows the
/// sea between them and neither pin.
///
/// Apple documents neither how far out a camera goes nor how wide it sees. Both constants
/// were measured on iOS 27.3 and macOS 27.3, on maps from 120 to 1,300 points wide.
extension MapCamera {
    /// Half the angle that a camera takes in from the top of the map to the bottom.
    private static let halfAngleOfView = Double.pi / 12
    /// The farthest a camera goes from the ground, and twice the widest it shows.
    private static let earth = MKMapRect.world.width
    /// The most a camera shows from north to south, a little more than half the earth.
    static let tallestView = 2 * tan(halfAngleOfView) * earth

    /// The camera that shows this part of the flat map in a view of the same shape.
    init(showing rect: MKMapRect) {
        let center = MKMapPoint(x: rect.midX, y: rect.midY).coordinate
        let height = rect.height * MKMetersPerMapPointAtLatitude(center.latitude)
        self.init(
            centerCoordinate: center,
            distance: height / (2 * tan(Self.halfAngleOfView))
        )
    }

    /// The most of the flat map that a view of this size can show: half the earth from
    /// west to east, or a little more than half from north to south, whichever comes first.
    static func widestView(in size: CGSize) -> MKMapSize {
        let mapPointsToAPoint = min(earth / 2 / size.width, tallestView / size.height)
        return MKMapSize(
            width: size.width * mapPointsToAPoint,
            height: size.height * mapPointsToAPoint
        )
    }

    /// The height at which a view this wide shows the most: half the earth from west to
    /// east, and as much from north to south as a camera takes in. A higher view shows no
    /// more to the north and south, and less to the west and east.
    static func heightThatShowsMost(inViewOfWidth width: CGFloat) -> CGFloat {
        width * tallestView / (earth / 2)
    }
}
