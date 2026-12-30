import CheeseWizCore
import MapKit
import SwiftUI
import Testing

@testable import CheeseWiz

/// Which regions one map can show, and where they and their names stand on it. No map is
/// drawn.
@MainActor
struct FittedRegionsTests {
    private static let somerset = MappedRegion.made("Somerset, England", 51.1, -2.9)
    private static let humboldt = MappedRegion.made("Humboldt County, California", 40.75, -123.9)
    private static let india = MappedRegion.made("Northern India", 29.5, 76.5, span: 1_560_000)
    private static let waikato = MappedRegion.made("Waikato, New Zealand", -37.8, 175.3)
    private static let russia = MappedRegion.made("Russia", 61.5, 105, span: 9_180_000)

    private let world = MKMapRect.world.width

    // MARK: How much a map shows

    /// As measured on maps of these sizes, in parts of the earth.
    @Test(arguments: [
        (CGSize(width: 180, height: 100), 0.5, 0.2778),
        (CGSize(width: 300, height: 300), 0.5, 0.5),
        (CGSize(width: 390, height: 450), 0.4644, 0.5359),
        (CGSize(width: 120, height: 600), 0.1072, 0.5359),
        (CGSize(width: 1300, height: 400), 0.5, 0.1538),
    ])
    func aMapShowsHalfTheEarthAtTheMost(size: CGSize, width: Double, height: Double) {
        let widest = MapCamera.widestView(in: size)
        #expect(abs(widest.width / world - width) < 0.0001)
        #expect(abs(widest.height / world - height) < 0.0001)
    }

    /// From as far away as the earth is wide, a camera over the equator sees a little more
    /// than half of it, as measured.
    @Test func theCameraIsOverTheMiddleAsFarAwayAsTheHeightNeeds() {
        let high = 0.5359 * world
        let rect = MKMapRect(x: 0.4 * world, y: (world - high) / 2, width: 0.2 * world, height: high)
        let camera = MapCamera(showing: rect)
        #expect(abs(camera.centerCoordinate.latitude) < 0.001)
        #expect(abs(camera.centerCoordinate.longitude) < 0.001)
        #expect(abs(camera.distance / 40_075_017 - 1) < 0.01)
        #expect(camera.heading == 0)
        #expect(camera.pitch == 0)

        let half = rect.insetBy(dx: rect.width / 4, dy: rect.height / 4)
        #expect(abs(MapCamera(showing: half).distance / camera.distance - 0.5) < 0.001)
    }

    /// At that height a view shows the most both ways, and higher, less from west to east.
    @Test(arguments: [180.0, 366, 1300])
    func aViewShowsTheMostAtOneHeight(width: Double) {
        let height = MapCamera.heightThatShowsMost(inViewOfWidth: width)
        let most = MapCamera.widestView(in: CGSize(width: width, height: height))
        #expect(abs(most.width / world - 0.5) < 0.0001)
        #expect(abs(most.height / world - 0.5359) < 0.0001)
        let higher = MapCamera.widestView(in: CGSize(width: width, height: height * 1.2))
        #expect(higher.width < most.width * 0.9)
        #expect(abs(higher.height - most.height) < 1)
    }

    // MARK: Which regions are in sight

    @Test func twoRegionsAnOceanApartAreBothInSightOnASmallMap() {
        let size = CGSize(width: 300, height: 300)
        let fitted = FittedRegions([Self.somerset, Self.humboldt], in: size)
        #expect(fitted.held == [Self.somerset, Self.humboldt])
        #expect(fitted.leftOut.isEmpty)
        expectPinsInSight(fitted)
    }

    /// Through the Pacific as well as through the Atlantic, more than half the earth.
    @Test func regionsSpreadTooWideAreShownWithoutTheFewest() {
        let regions = [Self.humboldt, Self.somerset, Self.india]
        let fitted = FittedRegions(regions, in: CGSize(width: 370, height: 250))
        #expect(fitted.held == [Self.humboldt, Self.somerset])
        #expect(fitted.leftOut == [Self.india])
        expectPinsInSight(fitted)
    }

    @Test func aRegionWiderThanAMapCanShowHasItsPinInTheMiddle() {
        let size = CGSize(width: 300, height: 300)
        let fitted = FittedRegions([Self.russia], in: size)
        #expect(fitted.held == [Self.russia])
        #expect(abs(fitted.frameOfPin(of: Self.russia).midX - 150) < 0.01)
        #expect(abs(fitted.rect.width / world - 0.5) < 0.0001)
    }

    @Test func noRegionLeavesNoneOut() {
        let fitted = FittedRegions([], in: CGSize(width: 300, height: 200))
        #expect(fitted.held.isEmpty)
        #expect(fitted.leftOut.isEmpty)
        #expect(abs(fitted.rect.midX / world - 0.5) < 0.0001)
    }

    /// Every list that can be made of these, on maps of every shape, with the insets of the
    /// Atlas and of a page.
    @Test(arguments: [
        CGSize(width: 370, height: 250), CGSize(width: 180, height: 100),
        CGSize(width: 400, height: 387), CGSize(width: 120, height: 600),
        CGSize(width: 1300, height: 400), CGSize(width: 20, height: 20),
    ], [MapInsets.pins, .ofPage(tallestName: nil), .ofPage(tallestName: 30)])
    func theMostRegionsThereIsRoomForAreInSight(size: CGSize, insets: MapInsets) throws {
        let places = [
            Self.somerset, Self.india, Self.waikato, Self.humboldt, Self.russia,
            .made("Patagonia", -45, -70), .made("Hokkaido", 43, 143), .made("Svalbard", 78.7, 16),
        ]
        func lists(of regions: [MappedRegion]) -> [[MappedRegion]] {
            guard let first = regions.first else { return [[]] }
            let rest = lists(of: Array(regions.dropFirst()))
            return rest + rest.map { [first] + $0 }
        }
        let widest = MapCamera.widestView(in: size)
        let mapPointsToAPoint = widest.width / size.width
        let room = insets.room(in: size)
        func isRoom(for regions: [MappedRegion]) -> Bool {
            let pins = MapFrame(holdingPinsOf: regions)
            let rows = regions.map { MKMapPoint($0.coordinate).y }
            return regions.count == 1
                || pins.longitudeDelta / 360 * world <= max(room.width, 0) * mapPointsToAPoint
                    && rows.max()! - rows.min()! <= max(room.height, 0) * mapPointsToAPoint
        }
        for regions in lists(of: places) where !regions.isEmpty {
            let fitted = FittedRegions(regions, in: size, insets: insets)
            let names = regions.map(\.name)
            let most = lists(of: regions).filter { !$0.isEmpty && isRoom(for: $0) }.map(\.count).max()
            // The first list that fails is enough to go by.
            try #require(fitted.held.count == most, "\(names)")
            try #require(fitted.held == regions.filter(fitted.held.contains), "\(names)")
            try #require(fitted.leftOut == regions.filter { !fitted.held.contains($0) }, "\(names)")
            try #require(fitted.rect.width <= widest.width * 1.0001, "\(names)")
            try #require(fitted.rect.minY >= 0 && fitted.rect.maxY <= world, "\(names)")
            if room.width > 0, room.height > 0 { expectPinsInSight(fitted, insets: insets) }
        }
    }

    /// What the Atlas opens with on a phone.
    @Test func allTheStarterRegionsButOneAreInSightOnAPhone() throws {
        let regions = try Atlas.ofTheStarters().pins.map(\.region)
        let fitted = FittedRegions(regions, in: CGSize(width: 400, height: 387))
        #expect(regions.count == 38)
        #expect(fitted.leftOut.map(\.name) == ["Northern India"])
        expectPinsInSight(fitted)
    }

    /// The regions an owner has chosen are shown as they are, whatever else would fit.
    @Test func theRegionsItsOwnerHasChosenAreTheOnesInSight() {
        let regions = [Self.somerset, Self.humboldt, Self.india]
        let size = CGSize(width: 370, height: 250)
        let fitted = FittedRegions(holding: [Self.india], of: regions, in: size, insets: .pins)
        #expect(fitted.held == [Self.india])
        #expect(fitted.leftOut == [Self.somerset, Self.humboldt])
        #expect(abs(fitted.frameOfPin(of: Self.india).midX - 185) < 0.01)
    }

    /// As high as that, the map still shows both pins whole. A point higher, it cannot.
    @Test func aMapCanBeTooHighForRegionsAnOceanApart() {
        let regions = [Self.somerset, Self.humboldt]
        let highest = FittedRegions.greatestHeight(showing: regions, inViewOfWidth: 366, insets: .pins)
        #expect((400...572).contains(highest))
        let fits = CGSize(width: 366, height: highest - 0.01)
        #expect(FittedRegions.mostThatFit(of: regions, in: fits, insets: .pins) == regions)
        let tooHigh = CGSize(width: 366, height: highest + 1)
        #expect(FittedRegions.mostThatFit(of: regions, in: tooHigh, insets: .pins).count == 1)
        let near = [Self.somerset, MappedRegion.made("Brie, France", 48.85, 3.1)]
        #expect(FittedRegions.greatestHeight(showing: near, inViewOfWidth: 366, insets: .pins) > 5000)
        #expect(FittedRegions.greatestHeight(showing: [], inViewOfWidth: 366, insets: .pins) == .infinity)
    }

    /// Whole, inside the insets, and in a rectangle of the shape of the map.
    private func expectPinsInSight(
        _ fitted: FittedRegions,
        insets: MapInsets = .pins,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let half = FittedRegions.pinSize / 2
        let room = CGRect(
            x: insets.side - half,
            y: insets.top - half,
            width: fitted.size.width - 2 * (insets.side - half),
            height: fitted.size.height - insets.top - insets.bottom + 2 * half
        )
        // The flat map ends in the north and south, and a map that would show more is moved.
        let isMoved = fitted.rect.minY < 1 || fitted.rect.maxY > world - 1
        let allowed = isMoved ? CGRect(origin: .zero, size: fitted.size) : room
        for region in fitted.held {
            let pin = fitted.frameOfPin(of: region)
            #expect(
                allowed.insetBy(dx: -0.01, dy: -0.01).contains(pin),
                "\(region.name) at \(pin)",
                sourceLocation: sourceLocation
            )
        }
        let shape = fitted.rect.width / fitted.rect.height
        #expect(
            abs(shape / (fitted.size.width / fitted.size.height) - 1) < 0.0001,
            sourceLocation: sourceLocation
        )
    }

    // MARK: Names of the pins

    private let map = CGSize(width: 200, height: 160)
    private let name = CGSize(width: 80, height: 16)

    /// On a map 200 by 160 that is framed on all its pins, unless said otherwise.
    private func offsets(
        of pins: [CGPoint],
        sizes: [CGSize?],
        in size: CGSize? = nil,
        top: CGFloat = 48,
        framed: CGRect? = nil,
        areOwed: Bool = true
    ) -> [CGSize?]? {
        let size = size ?? map
        return PinNames.offsets(
            of: pins,
            sizes: sizes,
            in: size,
            top: top,
            framed: framed ?? CGRect(origin: .zero, size: size),
            areOwed: areOwed
        )
    }

    /// Under the pin, in the middle: 14 points of pin, 2 of space, half of the name.
    @Test func aNameStandsUnderItsPin() {
        let offsets = offsets(of: [CGPoint(x: 100, y: 80)], sizes: [name])
        #expect(offsets == [CGSize(width: 0, height: 24)])
    }

    @Test(arguments: [(20.0, 22.0), (190, -32)])
    func aNameIsMovedSidewaysUntilItIsWholeOnTheMap(pin: Double, moved: Double) {
        let offsets = offsets(of: [CGPoint(x: pin, y: 80)], sizes: [name])
        #expect(offsets == [CGSize(width: moved, height: 24)])
    }

    @Test func aNameWithNoRoomUnderItsPinStandsOverIt() {
        let offsets = offsets(of: [CGPoint(x: 100, y: 140)], sizes: [name])
        #expect(offsets == [CGSize(width: 0, height: -24)])
    }

    /// Two pins one above the other: the name of the upper one would lie on the lower pin.
    @Test func aNameThatWouldLieOnAnotherPinStandsOverItsOwn() {
        let pins = [CGPoint(x: 100, y: 90), CGPoint(x: 100, y: 125)]
        let offsets = offsets(of: pins, sizes: [name, name])
        #expect(offsets == [CGSize(width: 0, height: -24), CGSize(width: 0, height: 24)])
    }

    /// Two pins side by side: the second name would lie on the first.
    @Test func aNameThatWouldLieOnAnotherNameStandsOverItsPin() {
        let pins = [CGPoint(x: 80, y: 90), CGPoint(x: 120, y: 90)]
        let offsets = offsets(of: pins, sizes: [name, name])
        #expect(offsets == [CGSize(width: 0, height: 24), CGSize(width: 0, height: -24)])
    }

    /// Names of two lines, and the first pin 36 points above the second and to the left of
    /// it. With the upper name under its pin, the lower name would lie on it wherever it
    /// stood. So the names are placed from the lowest pin up.
    @Test func theLowerOfTwoPinsHasItsNameUnderItAndTheUpperOverIt() {
        let tall = CGSize(width: 100, height: 40)
        let pins = [CGPoint(x: 60, y: 110), CGPoint(x: 140, y: 146)]
        let high = CGSize(width: 200, height: 260)
        let offsets = offsets(of: pins, sizes: [tall, tall], in: high, top: 48)
        #expect(offsets == [CGSize(width: 0, height: -36), CGSize(width: 0, height: 36)])
    }

    /// Apple's mark stands in the lower left corner of the map, 100 points wide and 32
    /// high. A name that would lie on it stands over its pin, and under it all the same
    /// where over it is no place: the top of this map is kept for its buttons.
    @Test func aNameStandsOnApplesMarkOnlyWhereItHasNoOtherPlace() {
        let pin = [CGPoint(x: 90, y: 110)]
        #expect(offsets(of: pin, sizes: [name]) == [CGSize(width: 0, height: -24)])
        #expect(offsets(of: pin, sizes: [name], top: 100) == [CGSize(width: 0, height: 24)])
        // East of the mark, and above it, a name is under its pin as ever.
        #expect(offsets(of: [CGPoint(x: 150, y: 110)], sizes: [name]) == [CGSize(width: 0, height: 24)])
        #expect(offsets(of: [CGPoint(x: 90, y: 90)], sizes: [name]) == [CGSize(width: 0, height: 24)])
    }

    /// The top of the map is kept for its buttons: no name stands there.
    @Test func pinsTooNearForTheirNamesHaveNoAnswer() {
        let pins = [CGPoint(x: 80, y: 70), CGPoint(x: 120, y: 70)]
        #expect(offsets(of: pins, sizes: [name, name]) == nil)
        #expect(offsets(of: pins, sizes: [name, name], top: 0) != nil)
        // Where no name is owed, the second pin goes without.
        #expect(
            offsets(of: pins, sizes: [name, name], areOwed: false) == [CGSize(width: 0, height: 24), nil]
        )
    }

    /// The map is framed on the pin to the left. The other is on the map as well, in its
    /// margin, and has a name only where the first leaves it a place.
    @Test func aPinTheMapOnlyHappensToReachCanGoWithoutItsName() {
        let pins = [CGPoint(x: 80, y: 70), CGPoint(x: 120, y: 70)]
        let framed = CGRect(x: 14, y: 62, width: 80, height: 60)
        #expect(
            offsets(of: pins, sizes: [name, name], framed: framed) == [CGSize(width: 0, height: 24), nil]
        )
        // The second of them first, and lower, and still the last to be given a place.
        let turned = [CGPoint(x: 120, y: 72), CGPoint(x: 80, y: 70)]
        #expect(
            offsets(of: turned, sizes: [name, name], framed: framed) == [nil, CGSize(width: 0, height: 24)]
        )
        let apart = [CGPoint(x: 50, y: 70), CGPoint(x: 150, y: 70)]
        #expect(offsets(of: apart, sizes: [name, name], framed: framed)?.count { $0 != nil } == 2)
    }

    /// A joined pin has no name, and is in the way of the others' like any pin.
    @Test func aPinWithoutANameGetsNone() {
        let pins = [CGPoint(x: 100, y: 90), CGPoint(x: 100, y: 125)]
        let offsets = offsets(of: pins, sizes: [name, nil])
        #expect(offsets == [CGSize(width: 0, height: -24), nil])
    }

    /// Wider than the map, or with a pin so near the edges that the name is cut both under
    /// and over it: left out, and in nobody's way.
    @Test func aNameThatCannotBeWholeIsLeftOut() {
        let wide = CGSize(width: 220, height: 16)
        let tall = CGSize(width: 80, height: 70)
        let pins = [CGPoint(x: 100, y: 100)]
        #expect(offsets(of: pins, sizes: [wide]) == [nil])
        #expect(offsets(of: pins, sizes: [tall]) == [nil])
    }
}
