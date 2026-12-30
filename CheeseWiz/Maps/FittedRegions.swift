import CheeseWizCore
import MapKit
import SwiftUI

/// The regions a map of one size shows at once, and the part of the flat map that shows
/// them. A map shows half the earth at the most, so regions spread wider than that do not
/// all fit.
struct FittedRegions {
    /// How wide a pin is, in points.
    static let pinSize: CGFloat = 28

    let size: CGSize
    /// The regions whose pins are in sight.
    let held: [MappedRegion]
    let leftOut: [MappedRegion]
    let rect: MKMapRect

    /// As many of the regions as the map can show.
    init(_ regions: [MappedRegion], in size: CGSize, insets: MapInsets = .pins) {
        let held = Self.mostThatFit(of: regions, in: size, insets: insets)
        self.init(holding: held, of: regions, in: size, insets: insets)
    }

    /// The regions its owner has found to fit: see `MapArrangement`.
    init(
        holding held: [MappedRegion],
        of regions: [MappedRegion],
        in size: CGSize,
        insets: MapInsets
    ) {
        self.size = size
        self.held = held
        let identifiers = Set(held.map(\.id))
        leftOut = regions.filter { !identifiers.contains($0.id) }
        rect = Self.rect(showing: held, in: size, insets: insets).keptOnTheMap
    }

    /// The regions with their surroundings, or, where a map cannot show as much, as much as
    /// it can around their pins.
    private static func rect(
        showing regions: [MappedRegion],
        in size: CGSize,
        insets: MapInsets
    ) -> MKMapRect {
        let whole = MapFrame(holding: regions).mapRect(filling: size, insets: insets)
        let widest = MapCamera.widestView(in: size)
        guard whole.width > widest.width || whole.height > widest.height else { return whole }
        let pins = MapFrame(holdingPinsOf: regions).mapRect
        return MKMapRect(
            around: MKMapPoint(x: pins.midX, y: pins.midY),
            in: size,
            insets: insets,
            mapPointsToAPoint: widest.width / size.width
        )
    }

    /// The most regions whose pins one map can hold inside its insets, in the order of the
    /// list. Of two choices with as many, the one found first, so the same list gives the
    /// same answer.
    static func mostThatFit(
        of regions: [MappedRegion],
        in size: CGSize,
        insets: MapInsets
    ) -> [MappedRegion] {
        let widest = MapCamera.widestView(in: size)
        let mapPointsToAPoint = widest.width / size.width
        // A map smaller than its insets still holds one region.
        let room = MKMapSize(
            width: max(widest.width - 2 * insets.side * mapPointsToAPoint, 0),
            height: max(widest.height - (insets.top + insets.bottom) * mapPointsToAPoint, 0)
        )
        let points = regions.map { MKMapPoint($0.coordinate) }
        var most: [Int] = []
        // The best view there is can be moved until a pin is at its western edge and
        // another at its northern one, so only such views are tried.
        for west in points {
            let column = points.indices
                .filter { points[$0].distanceEast(of: west) <= room.width }
                .sorted { points[$0].y < points[$1].y }
            var north = 0
            for south in column.indices {
                while points[column[south]].y - points[column[north]].y > room.height { north += 1 }
                if south - north >= most.count { most = Array(column[north...south]) }
            }
            if most.count == regions.count { break }
        }
        return most.sorted().map { regions[$0] }
    }

    /// The highest a map of this width can be and still show the pins of these regions from
    /// west to east: a higher one shows less of the earth that way. Without end for pins
    /// that any map shows.
    static func greatestHeight(
        showing regions: [MappedRegion],
        inViewOfWidth width: CGFloat,
        insets: MapInsets
    ) -> CGFloat {
        let across = MapFrame(holdingPinsOf: regions).mapRect.width
        let room = width - 2 * insets.side
        guard regions.count > 1, room > 0 else { return .infinity }
        return max(
            room * MapCamera.tallestView / across,
            MapCamera.heightThatShowsMost(inViewOfWidth: width)
        )
    }
}

extension MKMapPoint {
    /// How far one has to go east from the other point to come to this one.
    fileprivate func distanceEast(of other: MKMapPoint) -> Double {
        let distance = (x - other.x).truncatingRemainder(dividingBy: MKMapRect.world.width)
        return distance < 0 ? distance + MKMapRect.world.width : distance
    }
}

/// Where the names of the pins of a map stand: each under its pin, or over it where that
/// place is taken, and moved sideways as far as keeps it on the map.
enum PinNames {
    /// The space between a pin and its name, and between a name and the edge of the map.
    static let gap: CGFloat = 2
    /// The part of a map's lower left corner where Apple's mark and the link to its terms
    /// stand, as measured on a phone.
    static let mark = CGSize(width: 100, height: 32)

    /// How far the middle of each name is from the middle of its pin. Nil for a pin that
    /// has no name, or none that is whole on the map.
    ///
    /// Where the pins the map is framed on are owed their names, the whole answer is nil
    /// when the name of one would lie on a pin or on another name: such pins are too near
    /// each other to be named apart. A pin that is not owed its name has it where a place
    /// is left, or none.
    /// - Parameters:
    ///   - pins: The middle of every pin in sight.
    ///   - sizes: The size of the name of each, nil for a pin without a name.
    ///   - top: How much of the top of the map is kept free of names.
    ///   - framed: The part of the map that holds the pins it is framed on. Their names
    ///     are placed first.
    ///   - areOwed: Whether those pins are owed their names.
    static func offsets(
        of pins: [CGPoint],
        sizes: [CGSize?],
        in size: CGSize,
        top: CGFloat,
        framed: CGRect,
        areOwed: Bool
    ) -> [CGSize?]? {
        let pinSize = FittedRegions.pinSize
        let frames = pins.map { middle in
            CGRect(
                x: middle.x - pinSize / 2,
                y: middle.y - pinSize / 2,
                width: pinSize,
                height: pinSize
            )
        }
        let map = CGRect(x: gap, y: top, width: size.width - 2 * gap, height: size.height - top - gap)
        // The insets of a map leave a name the room it needs and none to spare, and the
        // arithmetic that places the pins is not that exact.
        let roomy = map.insetBy(dx: 0, dy: -0.5)
        let marked = CGRect(
            x: 0, y: size.height - mark.height, width: mark.width, height: mark.height
        )
        var names: [CGRect] = []
        var offsets = [CGSize?](repeating: nil, count: pins.count)
        // A pin on the edge of that part is in it, whatever the arithmetic has made of it.
        let isFramed = pins.map(framed.insetBy(dx: -0.5, dy: -0.5).contains)
        // The pins the map is framed on come first. Among them and among the others, from
        // the lowest up: its name under it is then in the way of no pin, and the name over
        // a higher pin is in the way of none below.
        let order = frames.indices.sorted { first, second in
            (isFramed[first] ? 1 : 0, frames[first].midY, second)
                > (isFramed[second] ? 1 : 0, frames[second].midY, first)
        }
        for index in order {
            let pin = frames[index]
            guard let name = sizes[index], name.width <= map.width else { continue }
            let west = min(max(pin.midX - name.width / 2, map.minX), map.maxX - name.width)
            let places = [pin.maxY + gap, pin.minY - gap - name.height]
                .map { CGRect(origin: CGPoint(x: west, y: $0), size: name) }
                .filter(roomy.contains)
            // A name stands on Apple's mark only where it has no other place.
            let offTheMark = places.filter { !marked.intersects($0) }
            let free = (offTheMark + places.filter(marked.intersects)).first { place in
                !names.contains(where: place.intersects)
                    && !frames.indices.contains { $0 != index && frames[$0].intersects(place) }
            }
            guard let free else {
                // Cut off wherever it stands, it is left out. Otherwise it is in the way.
                guard places.isEmpty || !isFramed[index] || !areOwed else { return nil }
                continue
            }
            names.append(free)
            offsets[index] = CGSize(width: free.midX - pin.midX, height: free.midY - pin.midY)
        }
        return offsets
    }
}
