import CheeseWizCore
import MapKit
import SwiftUI
import Testing

@testable import CheeseWiz

/// What the map of a page decides about itself, for every pair of starter regions and a
/// dozen longer lists, in views from 160 to 1,400 points each way and at three text sizes.
/// No map is drawn, and texts are measured by `MadeTexts`.
@MainActor
struct MapArrangementTests {
    // MARK: The order of the decision

    private let somerset = MappedRegion.made("Somerset, England", 51.1, -2.9)
    private let humboldt = MappedRegion.made("Humboldt County, California", 40.75, -123.9)
    private let kenya = MappedRegion.made("Kenya", -0.5, 37.5)
    /// Of names of one line.
    private let tallestName: CGFloat = 16

    @Test func theMapIsAsHighAsWhatIsUnderItLeaves() {
        let arrangement = MapArrangement(
            of: [somerset],
            in: CGSize(width: 366, height: 300),
            tallestName: tallestName,
            longestUnder: 30
        )
        #expect(arrangement.held == [somerset])
        #expect(arrangement.leftOut.isEmpty)
        #expect(arrangement.leastHeight == 170)
        #expect(arrangement.mapHeight(inHeight: 300, under: 30) == 270)
        #expect(arrangement.mapHeight(inHeight: 180, under: 30) == 170)
        #expect(arrangement.neededHeight(under: 30) == 200)
        #expect(arrangement.idealHeight(under: 30, longestUnder: 30) == 200)
    }

    /// Gone closer to the regions of a pin, the lowest map has room for two pins one above
    /// the other, each 28 points high: with names of one line, of three, and with none on
    /// the pins. A name can stand over the upper one and under the lower one.
    @Test(arguments: [(16, 170), (60, 258), (nil, 132)] as [(CGFloat?, CGFloat)])
    func theLowestMapHasRoomForTwoPins(tallestName: CGFloat?, lowest: CGFloat) {
        let arrangement = MapArrangement(
            of: [somerset], in: .zero, tallestName: tallestName, longestUnder: 0
        )
        #expect(arrangement.leastHeight == lowest)
        #expect(arrangement.insets == .ofPage(tallestName: tallestName))
        let closer = arrangement.insets.closer(tallestName: tallestName)
        #expect(closer.room(in: CGSize(width: 366, height: lowest)).height == 56)
        #expect(closer.top == 62 + (tallestName.map { $0 + 2 } ?? 0))
    }

    /// The map that hung: 366 points wide and 572 high, with regions an ocean apart. A map
    /// that high shows less of the earth from west to east than a lower one, and leaves
    /// one of them out. So it is made no higher than shows both, whatever is under it.
    @Test func aMapIsNoHigherThanShowsItsRegions() {
        let size = CGSize(width: 366, height: 572)
        let arrangement = MapArrangement(
            of: [somerset, humboldt],
            in: size,
            tallestName: tallestName,
            longestUnder: 60
        )
        #expect(arrangement.leftOut.isEmpty)
        #expect((400...545).contains(arrangement.greatestHeight))
        #expect(arrangement.mapHeight(inHeight: 572, under: 28) == arrangement.greatestHeight)
        #expect(arrangement.mapHeight(inHeight: 572, under: 20) == arrangement.greatestHeight)
        #expect(arrangement.mapHeight(inHeight: 572, under: 172) == 400)
        let map = CGSize(width: 366, height: arrangement.greatestHeight)
        let fitting = FittedRegions.mostThatFit(of: [somerset, humboldt], in: map, insets: arrangement.insets)
        #expect(fitting.count == 2)
    }

    /// Somerset and Kenya are a sixth of the earth apart from north to south. A map 366 wide
    /// shows that between its insets when it is 219 points high or more.
    @Test func whatIsLeftOutIsDecidedForTheLowestTheMapCanGet() {
        let size = CGSize(width: 366, height: 300)
        func arrangement(longestUnder: CGFloat) -> MapArrangement {
            MapArrangement(
                of: [somerset, kenya], in: size, tallestName: tallestName, longestUnder: longestUnder
            )
        }
        // With all its words the map is still 219 high: both regions, whatever the words.
        #expect(arrangement(longestUnder: 81).leftOut.isEmpty)
        // The words could leave it 217: one is left out, though the words that say so then
        // leave more.
        let lower = arrangement(longestUnder: 83)
        #expect(lower.leftOut.count == 1)
        #expect(lower.mapHeight(inHeight: 300, under: 60) == 240)
        #expect(lower.leavesOutWhenLowest)
    }

    /// Asked what height it would like, a map answers for its least height: with room for
    /// the names of all its regions where it can leave any out at some height.
    @Test func theHeightAMapAsksForDoesNotFollowFromTheHeightItHas() {
        for height in [0.0, 200, 300, 900] {
            let size = CGSize(width: 366, height: height)
            let near = MapArrangement(of: [somerset], in: size, tallestName: tallestName, longestUnder: 90)
            #expect(near.idealHeight(under: 30, longestUnder: 90) == 200)
            let far = MapArrangement(
                of: [somerset, kenya], in: size, tallestName: tallestName, longestUnder: 90
            )
            #expect(far.idealHeight(under: 30, longestUnder: 90) == 260)
            #expect(far.idealHeight(under: 60, longestUnder: 90) == 260)
        }
    }

    // MARK: Every map

    private static let heights: [CGFloat] = [160, 200, 270, 366, 480, 572, 760, 1024, 1400]

    /// All the maps of one width, each list of regions going through the heights one after
    /// the other in one map, as a map that is resized does, and beside it in new maps.
    @Test(arguments: [160.0, 180, 221, 300, 366, 430, 560, 740, 1024, 1400], MadeTexts.all)
    func everyMapShowsOrNamesEveryRegion(width: CGFloat, texts: MadeTexts) throws {
        var failures: [String] = []
        for (index, regions) in try Self.lists().enumerated() {
            var resized = MapFraming()
            resized.pin(regions)
            var ideal: CGFloat?
            // The longer lists, and one pair in eight.
            let isResized = regions.count > 2 || index.isMultiple(of: 8)
            for height in Self.heights {
                let size = CGSize(width: width, height: height)
                let fresh = LaidOut(regions, in: size, texts: texts)
                failures += fresh.faults
                if isResized {
                    fresh.show(in: &resized)
                    var new = MapFraming()
                    new.pin(regions)
                    fresh.show(in: &new)
                    if resized.position != new.position
                        || resized.pins.map(\.name) != new.pins.map(\.name)
                        || resized.pins.map(\.id) != new.pins.map(\.id)
                    {
                        failures.append("\(fresh.title): not as a new map of this size")
                    }
                }
                if let ideal, ideal != fresh.idealHeight {
                    failures.append("\(fresh.title): would like \(fresh.idealHeight), was \(ideal)")
                }
                ideal = fresh.idealHeight
            }
        }
        #expect(failures.isEmpty, "\(failures.count) faults, the first: \(failures.prefix(5))")
    }

    /// Where the old map went round without end: 370 points wide, at every height from 400
    /// to 760, for every pair of starter regions.
    @Test func aTallMapOfTwoRegionsFarApartIsDecidedAtOnce() throws {
        var failures: [String] = []
        var capped = 0
        for regions in try Self.lists() where regions.count == 2 {
            for height in stride(from: 400.0, through: 760, by: 10) {
                let laidOut = LaidOut(regions, in: CGSize(width: 370, height: height), texts: .ordinary)
                failures += laidOut.faults
                if laidOut.mapSize.height < height - laidOut.under - 0.01 { capped += 1 }
            }
        }
        #expect(failures.isEmpty, "\(failures.count) faults, the first: \(failures.prefix(5))")
        // The pairs an ocean apart, on the maps too high to show them.
        #expect(capped > 100)
    }

    /// Every pair of the 38 starter regions, and lists of three to six: near each other
    /// and far apart, in one spot, across the 180th meridian, near a pole, and wider than
    /// any map shows.
    static func lists() throws -> [[MappedRegion]] {
        let starters = try Atlas.ofTheStarters().pins.map(\.region)
        func starter(_ start: String) throws -> MappedRegion {
            try #require(starters.first { $0.name.hasPrefix(start) })
        }
        var lists: [[MappedRegion]] = []
        for first in starters.indices {
            for second in starters.indices.dropFirst(first + 1) {
                lists.append([starters[first], starters[second]])
            }
        }
        let waikato = MappedRegion.made("Waikato, New Zealand", -37.8, 175.3, span: 200_000)
        let svalbard = MappedRegion.made("Svalbard", 78.7, 16, span: 500_000)
        let patagonia = MappedRegion.made("Patagonia", -45, -70, span: 900_000)
        let hokkaido = MappedRegion.made("Hokkaido, Japan", 43, 143, span: 400_000)
        let russia = MappedRegion.made("Russia", 61.5, 105, span: 9_180_000)
        let fiji = MappedRegion.made("Fiji", -17.8, 178, span: 300_000)
        let samoa = MappedRegion.made("Samoa", -13.8, -172, span: 200_000)
        let north = MappedRegion.made("Jura Nord", 46.7, 5.9, span: 90_000)
        let south = MappedRegion.made("Jura Sud", 46.7, 5.9, span: 90_000)
        let village = MappedRegion.made("Roquefort-sur-Soulzon, France", 43.97, 2.99, span: 900)
        lists += [
            try [starter("Franche"), starter("Savoie"), starter("Mexico")],
            try [starter("Somerset"), starter("Valais"), starter("Oaxaca")],
            try [starter("Normandy"), starter("Savoie"), starter("Humboldt"), starter("Monterey")],
            try [starter("Humboldt"), starter("Lille"), starter("Northern India")],
            try [starter("Asturias"), waikato, starter("Brie")],
            try [fiji, samoa, starter("Humboldt")],
            [svalbard, patagonia, hokkaido, try starter("Somerset")],
            Array(starters.filter { $0.name.hasSuffix("France") }.prefix(6)),
            try [russia, starter("Northern India"), hokkaido, starter("Somerset")],
            try [north, south, starter("Fribourg"), starter("Mexico")],
            Array(starters.prefix(5)),
            Array(starters.suffix(6)),
            try [village, starter("Aveyron"), starter("Greece"), starter("Cyprus"), starter("Denmark")],
        ]
        return lists
    }
}

/// Stands in for the screen, which alone can measure text: letters of one width, in as
/// many lines as the width needs.
struct MadeTexts: CustomTestStringConvertible {
    let testDescription: String
    /// The height of a line of the names and notes, and the width of a letter in them.
    let line: CGFloat
    let letter: CGFloat
    /// The height of Show in Maps.
    let button: CGFloat
    /// As `RegionMap` has it: not at the accessibility text sizes.
    let namesPins: Bool

    static let ordinary = MadeTexts(testDescription: "large", line: 16, letter: 6.2, button: 22, namesPins: true)
    static let larger = MadeTexts(testDescription: "xxxLarge", line: 23, letter: 9.3, button: 31, namesPins: true)
    static let largest = MadeTexts(testDescription: "accessibility5", line: 52, letter: 22, button: 64, namesPins: false)
    static let all = [ordinary, larger, largest]

    static let gap: CGFloat = 8

    func height(of text: String, width: CGFloat) -> CGFloat {
        line * max(1, (CGFloat(text.count) * letter / width).rounded(.up))
    }

    /// With the padding of its chip.
    func sizeOfName(_ name: String, widest: CGFloat) -> CGSize {
        let padding = 2 * Self.gap
        let width = CGFloat(name.count) * letter
        return CGSize(
            width: min(width + padding, widest),
            height: height(of: name, width: max(widest - padding, letter))
        )
    }

    /// All that is under the map, with the space between it and the map.
    func under(tooFar: [MappedRegion], of regions: [MappedRegion], width: CGFloat) -> CGFloat {
        var parts = [button]
        if !namesPins, !regions.isEmpty {
            parts.append(height(of: regions.map(\.name).inOneLine, width: width))
        }
        if !tooFar.isEmpty {
            let note = String(localized: .mapTooFar(tooFar.map(\.name).inOneLine))
            parts.append(height(of: note, width: width))
        }
        if regions.isEmpty { parts.append(line) }
        return parts.reduce(0) { $0 + $1 + Self.gap }
    }
}

/// A `RegionMap` as it lays itself out in a size, step by step as its views do, with the
/// texts of `MadeTexts`.
@MainActor
struct LaidOut {
    let regions: [MappedRegion]
    let size: CGSize
    let texts: MadeTexts
    let sizesOfNames: [UUID: CGSize]
    let insets: MapInsets
    let arrangement: MapArrangement
    let under: CGFloat
    let longestUnder: CGFloat
    let mapSize: CGSize

    init(_ regions: [MappedRegion], in size: CGSize, texts: MadeTexts) {
        self.regions = regions
        self.size = size
        self.texts = texts
        let widest = MapFraming.widestName(onMapOfWidth: size.width)
        sizesOfNames = Dictionary(
            uniqueKeysWithValues: regions.map { ($0.id, texts.sizeOfName($0.name, widest: widest)) }
        )
        let tallest = sizesOfNames.values.map(\.height).max() ?? 0
        longestUnder = texts.under(tooFar: regions, of: regions, width: size.width)
        arrangement = MapArrangement(
            of: regions,
            in: size,
            tallestName: texts.namesPins ? tallest : nil,
            longestUnder: longestUnder
        )
        insets = arrangement.insets
        under = texts.under(tooFar: arrangement.leftOut, of: regions, width: size.width)
        mapSize = CGSize(
            width: size.width,
            height: arrangement.mapHeight(inHeight: size.height, under: under)
        )
    }

    var title: String { "\(regions.map(\.name)) in \(Int(size.width)) x \(Int(size.height))" }

    var idealHeight: CGFloat { arrangement.idealHeight(under: under, longestUnder: longestUnder) }

    /// Tells a map what the page tells it.
    func show(in framing: inout MapFraming) {
        framing.frame(
            holding: arrangement.held,
            insets: insets,
            sizesOfNames: texts.namesPins ? sizesOfNames : nil
        )
        framing.resize(to: mapSize)
    }

    /// What is wrong with it: nothing, for a map that shows or names every region, cuts no
    /// pin and no name, and is as high as fits.
    var faults: [String] {
        var faults: [String] = []
        func fault(_ words: String) { faults.append("\(title), \(texts.testDescription): \(words)") }
        var framing = MapFraming()
        framing.pin(regions)
        show(in: &framing)
        guard let inSight = framing.inSight else { return ["\(title): no map"] }

        // The heights.
        if mapSize.height < arrangement.leastHeight { fault("map \(mapSize.height) high") }
        if mapSize.height > arrangement.greatestHeight + 0.01 { fault("map too high") }
        let whole = mapSize.height + under
        if whole > max(size.height, arrangement.neededHeight(under: under)) + 0.01 {
            fault("\(whole) high")
        }
        if size.height >= idealHeight, whole > size.height + 0.01 {
            fault("\(whole) high where \(idealHeight) is said to be enough")
        }
        if under > longestUnder { fault("more under it than at its longest") }

        // Every region is left out and named, or on a pin that is whole on the map and
        // clear of its corners. The flat map ends at 85 degrees north and south, and a map
        // that would go beyond is moved: its pins are whole, wherever they then are.
        let isMoved = inSight.minY < 1 || inSight.maxY > MKMapRect.world.height - 1
        let map = CGRect(origin: .zero, size: mapSize)
        let clear = isMoved ? map : map.divided(atDistance: MapInsets.corners, from: .minYEdge).remainder
        let pins = framing.pins
        let frames = pins.map { inSight.frameOfPin(at: $0.group.coordinate, inViewOfWidth: mapSize.width) }
        let leftOut = Set(arrangement.leftOut.map(\.id))
        if Set(framing.leftOut.map(\.id)) != leftOut { fault("the map leaves out other regions") }
        for region in regions where !leftOut.contains(region.id) {
            guard let index = pins.firstIndex(where: { $0.id.contains(region.id) }) else {
                fault("\(region.name) has no pin")
                continue
            }
            if !clear.insetBy(dx: -0.01, dy: -0.01).contains(frames[index]) {
                fault("\(region.name) at \(frames[index]) of \(mapSize)")
            }
        }
        if regions.count > 0, leftOut.count == regions.count { fault("no region on the map") }
        // A region that is said to be too far away is not seen on the map all the same.
        for (pin, frame) in zip(pins, frames) where !leftOut.isDisjoint(with: pin.id) {
            if !leftOut.isSuperset(of: pin.id) { fault("a region left out is joined with one that is not") }
            if map.intersects(frame) { fault("\(pin.group.regions[0].name) is left out and at \(frame)") }
        }

        // Every pin of one region that the map is framed on carries its name, and no name
        // is cut off, under a button, on a pin or on another name.
        var names: [CGRect] = []
        for (pin, frame) in zip(pins, frames) {
            let region = pin.group.regions[0]
            guard let offset = pin.name, let name = sizesOfNames[region.id] else {
                let isOwed = texts.namesPins && pin.group.regions.count == 1 && !leftOut.contains(region.id)
                if isOwed, !isMoved { fault("\(region.name) has no name") }
                continue
            }
            let place = CGRect(
                x: frame.midX + offset.width - name.width / 2,
                y: frame.midY + offset.height - name.height / 2,
                width: name.width,
                height: name.height
            )
            // To half a point, which the arithmetic is allowed.
            if !clear.insetBy(dx: 0, dy: -0.5).contains(place) { fault("name at \(place) of \(mapSize)") }
            if names.contains(where: place.intersects) { fault("name on a name") }
            if frames.contains(where: place.intersects) { fault("name on a pin") }
            names.append(place)
        }
        return faults
    }
}
