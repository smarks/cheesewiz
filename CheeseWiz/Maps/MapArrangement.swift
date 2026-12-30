import CheeseWizCore
import MapKit
import SwiftUI

/// What a `RegionMap` decides about itself: which regions its map leaves out, and how high
/// the map is. The words under the map name the regions left out, the map has the height the
/// words leave, and a map of another height shows other regions. So it is decided once, in
/// an order in which no step asks about a later one:
///
/// 1. The least height the map can get: what is left of the height when the words are at
///    their longest, naming every region.
/// 2. The regions left out: those that a map of that height cannot show with the others.
///    A higher map shows them too, as long as it is no higher than `greatestHeight`.
/// 3. The words, which whoever shows the map writes and measures.
/// 4. The height of the map: what the words leave, between the least and the greatest.
struct MapArrangement {
    /// The least room a map that has gone closer to a pin's regions has for their pins,
    /// from north to south: two of them are then far enough apart to stay two.
    static let leastRoom = 2 * FittedRegions.pinSize

    /// How far the pins the map opens on are kept from its edges.
    let insets: MapInsets
    let held: [MappedRegion]
    let leftOut: [MappedRegion]
    /// The lowest this map is. Where the height does not hold it and the words, they take
    /// more than the height.
    let leastHeight: CGFloat
    /// The highest the map can be and still show the regions it holds.
    let greatestHeight: CGFloat
    /// Whether a map of the least height leaves a region out.
    let leavesOutWhenLowest: Bool

    /// - Parameters:
    ///   - size: Of the map and all that is under it.
    ///   - tallestName: The height of the tallest name of a region, where the pins carry
    ///     their names.
    ///   - longestUnder: The height of all that is under the map, with the space between,
    ///     when it names every region.
    init(
        of regions: [MappedRegion],
        in size: CGSize,
        tallestName: CGFloat?,
        longestUnder: CGFloat
    ) {
        let insets = MapInsets.ofPage(tallestName: tallestName)
        self.insets = insets
        let closer = insets.closer(tallestName: tallestName)
        leastHeight = closer.top + Self.leastRoom + closer.bottom
        // A higher map than this shows no more to the north and south.
        let mostShown = MapCamera.heightThatShowsMost(inViewOfWidth: size.width)
        let leastHeight = leastHeight
        func fitting(inMapOfHeight height: CGFloat) -> [MappedRegion] {
            guard size.width > 0 else { return regions }
            let map = CGSize(width: size.width, height: max(leastHeight, min(height, mostShown)))
            return FittedRegions.mostThatFit(of: regions, in: map, insets: insets)
        }
        leavesOutWhenLowest = fitting(inMapOfHeight: leastHeight).count < regions.count
        let held = fitting(inMapOfHeight: max(leastHeight, size.height - longestUnder))
        self.held = held
        let identifiers = Set(held.map(\.id))
        leftOut = regions.filter { !identifiers.contains($0.id) }
        greatestHeight = FittedRegions.greatestHeight(
            showing: held,
            inViewOfWidth: size.width,
            insets: insets
        )
    }

    /// The height of the map, where it and what is under it have this height together.
    func mapHeight(inHeight height: CGFloat, under: CGFloat) -> CGFloat {
        max(leastHeight, min(height - under, greatestHeight))
    }

    /// The least height that holds the map and what is under it without anything cut off.
    func neededHeight(under: CGFloat) -> CGFloat {
        leastHeight + under
    }

    /// The height to give where any will do: enough at every height above it. Given more,
    /// the map can leave out other regions than it does when lowest, so wherever it can
    /// leave any out there is room for all the names.
    func idealHeight(under: CGFloat, longestUnder: CGFloat) -> CGFloat {
        leastHeight + (leavesOutWhenLowest ? max(under, longestUnder) : under)
    }
}
