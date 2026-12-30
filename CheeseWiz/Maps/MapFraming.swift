import CheeseWizCore
import MapKit
import SwiftUI

/// Decides what a `FramedMap` shows. It opens on all its regions, or on as many as fit, goes
/// closer to one or a few when they are chosen, and stays where the reader moves it.
///
/// Everything it answers follows from what it was last told, never from what it showed
/// before: a map that has changed its size shows what a new map of that size would.
struct MapFraming {
    private(set) var regions: [MappedRegion] = []
    private(set) var size = CGSize.zero
    /// The regions the map opens on, where its owner decides them.
    private var held: [MappedRegion]?
    private var insets = MapInsets.pins
    /// The size of each region's name, where pins carry their names.
    private var sizesOfNames: [UUID: CGSize]?
    private var closeUp: CloseUp?
    private var isStill = false
    /// Where the reader has moved the map to: the middle of what was in sight when it came
    /// to rest, and how much of the flat map a point of the view showed.
    private var readers: (middle: MKMapPoint, mapPointsToAPoint: Double)?
    /// Where the map has been sent again since it last changed its size, what it showed
    /// when it last was, and how many times: see `rest`.
    private var sentAgain: (to: MKMapRect, from: MKMapRect, times: Int)?
    /// So that it ends, whatever a map does.
    private static let mostTimesSentAgain = 8

    private enum CloseUp {
        /// One region with its surroundings.
        case region(MappedRegion)
        /// The pins of several, as near as they can be seen together. Their surroundings
        /// are left out: those of one can hold all the others and be no nearer.
        case pins([MappedRegion])
    }

    // MARK: What happens to the map

    /// It is given its regions, or others. Whatever it showed before was of the old ones.
    mutating func pin(_ regions: [MappedRegion]) {
        self.regions = regions
        showAll()
    }

    /// It is told how to show its regions.
    /// - Parameters:
    ///   - held: The regions it opens on, or nil for as many as fit.
    ///   - insets: How far the pins it opens on are kept from its edges.
    ///   - sizesOfNames: The size of each region's name, or nil for pins without names.
    mutating func frame(
        holding held: [MappedRegion]? = nil,
        insets: MapInsets = .pins,
        sizesOfNames: [UUID: CGSize]? = nil
    ) {
        self.held = held
        self.insets = insets
        self.sizesOfNames = sizesOfNames
    }

    mutating func resize(to size: CGSize) {
        self.size = size
        sentAgain = nil
    }

    /// Whether a map that shows this part of the flat map is where it is sent, to half a
    /// point of the view.
    private func isAt(_ sent: MKMapRect, showing rect: MKMapRect) -> Bool {
        let pointsToAMapPoint = size.width / sent.width
        let east = (rect.midX - sent.midX).remainder(dividingBy: MKMapRect.world.width)
        let apart = [east, rect.midY - sent.midY, rect.width - sent.width, rect.height - sent.height]
        return apart.allSatisfy { abs($0) * pointsToAMapPoint < 0.5 }
    }

    /// It can no longer be moved by the reader, or can again. One that no longer can shows
    /// all its regions, wherever it was left: the reader could not bring it back.
    mutating func hold(still isStill: Bool) {
        self.isStill = isStill
        if isStill { showAll() }
    }

    /// It comes to rest, moved there by the reader or by `position`.
    ///
    /// A map that is sent somewhere while its size is changing takes up the place at its
    /// old size, and keeps the scale and not the place when it gets the new one. So a map
    /// that rests where it was not sent is sent there again, each time it rests somewhere
    /// else: it can rest more than once before it has its new size. A map that rests where
    /// it was last sent from has not moved for the sending, and is left there: one that is
    /// sent beyond the end of the flat map never gets there.
    mutating func rest(showing rect: MKMapRect, movedByReader: Bool) {
        if movedByReader {
            // A map swiped just before it was held still can say so late.
            guard !isStill, size.width > 0 else { return }
            readers = (MKMapPoint(x: rect.midX, y: rect.midY), rect.width / size.width)
        } else if let framed, !isAt(framed, showing: rect) {
            var times = 0
            if let sentAgain, MKMapRectEqualToRect(sentAgain.to, framed) {
                if isAt(sentAgain.from, showing: rect) { return }
                times = sentAgain.times
            }
            if times < Self.mostTimesSentAgain { sentAgain = (framed, rect, times + 1) }
        }
    }

    mutating func showAll() {
        closeUp = nil
        readers = nil
    }

    /// Goes to a region that is out of sight. One that is in sight needs nothing.
    mutating func bringIntoSight(_ region: MappedRegion) {
        if regionsInSight.contains(region) { return }
        closeUp = .region(region)
        readers = nil
    }

    /// Goes as near to the regions of a pin as shows them all. Returns false, and stays,
    /// when they would be one pin there too, as two regions on one spot always are.
    mutating func part(_ pin: PinGroup) -> Bool {
        var parted = self
        parted.closeUp = .pins(pin.regions)
        parted.readers = nil
        let members = Set(pin.id)
        guard parted.pins.count(where: { !members.isDisjoint(with: $0.group.id) }) > 1 else {
            return false
        }
        self = parted
        return true
    }

    // MARK: What follows from it

    /// All the regions at once, or as many as fit. Nil until the map has a size.
    var opening: FittedRegions? {
        guard size.width > 0, size.height > 0 else { return nil }
        guard let held else { return FittedRegions(regions, in: size, insets: insets) }
        return FittedRegions(holding: held, of: regions, in: size, insets: insets)
    }

    /// Where the map has to be. Nil when it is to stay where it is: the reader moved it, or
    /// it has no size yet.
    var position: MapCameraPosition? {
        guard readers == nil, let framed else { return nil }
        var camera = MapCamera(showing: framed)
        // A map is only sent where it has not just been sent. Sent again, it is sent a
        // hair's breadth from there each time: less than a hundredth of a point of any view.
        // Nearer and not farther: a map does not go farther out than shows half the earth.
        if let sentAgain, MKMapRectEqualToRect(sentAgain.to, framed) {
            camera.distance *= 1 - Double(sentAgain.times) * 1e-9
        }
        return .camera(camera)
    }

    /// Whether showing all the regions would change anything.
    var canShowAll: Bool { !regions.isEmpty && (readers != nil || closeUp != nil) }

    /// The regions that are too far from the others to be in sight with them.
    var leftOut: [MappedRegion] { opening?.leftOut ?? [] }

    /// A name wider than this goes on to a second line.
    var widestName: CGFloat { Self.widestName(onMapOfWidth: size.width) }

    static func widestName(onMapOfWidth width: CGFloat) -> CGFloat {
        min(max(width - FittedRegions.pinSize, 0), 180)
    }

    /// The part of the flat map in sight: where the reader left the map, or where it is
    /// sent. Nil until the map has a size.
    var inSight: MKMapRect? {
        guard let readers else { return framed }
        // A map that changes its size keeps its middle and its scale.
        let width = readers.mapPointsToAPoint * size.width
        let height = readers.mapPointsToAPoint * size.height
        return MKMapRect(
            x: readers.middle.x - width / 2,
            y: readers.middle.y - height / 2,
            width: width,
            height: height
        )
    }

    /// The regions that have a pin: all of them, once the map has gone closer or the reader
    /// has moved it. A map that shows what it opened on has no pin for a region it leaves
    /// out that would be in sight all the same, cut off by an edge or under a button: the
    /// words beside the map say that it is too far away to show. The other regions it
    /// leaves out are `apart`: they keep their pins, out of sight, for a reader who moves
    /// the map there, and are not joined with the pins the map is framed on.
    private var pinned: (framed: [MappedRegion], apart: [MappedRegion]) {
        guard closeUp == nil, readers == nil, let opening else { return (regions, []) }
        let half = FittedRegions.pinSize / 2
        let reached = CGRect(origin: .zero, size: size).insetBy(dx: -half, dy: -half)
        let apart = opening.leftOut.filter { region in
            !reached.contains(opening.rect.place(of: region.coordinate, inViewOfWidth: size.width))
        }
        return (opening.held, apart)
    }

    /// The regions whose own pins would be in sight, in the order they were given.
    var regionsInSight: [MappedRegion] {
        guard let inSight else { return [] }
        let map = CGRect(origin: .zero, size: size)
        return pinned.framed.filter { region in
            map.contains(inSight.place(of: region.coordinate, inViewOfWidth: size.width))
        }
    }

    /// The pins at the scale of what is in sight. Where pins carry their names, those too
    /// near each other for their names are joined as well, the nearest first, until every
    /// name in sight has a place.
    var pins: [ShownPin] {
        guard let inSight else { return [] }
        let map = CGRect(origin: .zero, size: size)
        let pinned = pinned
        func joined(_ regions: [MappedRegion], within reach: Double) -> [PinGroup] {
            PinGroup.groups(
                of: regions,
                pointsAcrossTheEarth: inSight.pointsAcrossTheEarth(inViewOfWidth: size.width),
                pinSize: reach
            )
        }
        let apart = joined(pinned.apart, within: FittedRegions.pinSize)
        // The regions of a pin that the map has gone closer to. Their pins stay parted:
        // joined again for the sake of a name, pressing them would do nothing.
        var parted: Set<UUID>?
        if case .pins(let regions) = closeUp { parted = Set(regions.map(\.id)) }
        let room = framedInsets.room(in: size)
        var reach = FittedRegions.pinSize
        while true {
            let framed = joined(pinned.framed, within: reach)
            let groups = framed + apart
            guard let sizesOfNames else { return groups.map { ShownPin(group: $0, name: nil) } }
            let farther = reach * 1.2
            let staysParted =
                parted.map { parted in
                    joined(pinned.framed, within: farther)
                        .count { !parted.isDisjoint(with: $0.id) } > 1
                } ?? true
            let places = groups.map { inSight.place(of: $0.coordinate, inViewOfWidth: size.width) }
            // A pin that is in sight in part has no name, and is in the way of the others'.
            let half = FittedRegions.pinSize / 2
            let seen = groups.indices.filter { map.insetBy(dx: -half, dy: -half).contains(places[$0]) }
            let names = PinNames.offsets(
                of: seen.map { places[$0] },
                sizes: seen.map { index in
                    let regions = groups[index].regions
                    let isNamed = regions.count == 1 && map.contains(places[index])
                    return isNamed ? sizesOfNames[regions[0].id] : nil
                },
                in: size,
                top: MapInsets.corners,
                framed: CGRect(
                    x: framedInsets.side,
                    y: framedInsets.top,
                    width: max(room.width, 0),
                    height: max(room.height, 0)
                ),
                areOwed: staysParted
            )
            if let names {
                var offsets = [CGSize?](repeating: nil, count: groups.count)
                for (index, name) in zip(seen, names) { offsets[index] = name }
                return zip(groups, offsets).map(ShownPin.init)
            }
            // It ends: one pin for all the regions has no name.
            reach = farther
        }
    }

    /// How far the pins the map is sent to are kept from its edges. Show all regions comes
    /// up in a corner when the map goes closer.
    private var framedInsets: MapInsets {
        guard closeUp != nil else { return insets }
        let namesOfRegions = regions.compactMap { sizesOfNames?[$0.id]?.height }
        return insets.closer(tallestName: namesOfRegions.max())
    }

    /// Where the map is sent: closer to some regions, or to all of them.
    private var framed: MKMapRect? {
        guard let opening else { return nil }
        switch closeUp {
        case nil:
            return opening.rect
        case .region(let region):
            return FittedRegions([region], in: size, insets: framedInsets).rect
        case .pins(let regions):
            return MapFrame(holdingPinsOf: regions)
                .mapRect(filling: size, insets: framedInsets)
                .keptOnTheMap
        }
    }
}

/// A pin as a map draws it: the regions it stands for and, where it carries a name, how far
/// the middle of the name is from the middle of the pin.
struct ShownPin: Identifiable {
    let group: PinGroup
    let name: CGSize?

    var id: PinGroup.ID { group.id }
}
