import Foundation
import Testing

@testable import CheeseWizCore

/// The part of the globe a map shows for a list of regions, and the square a found region
/// is given.
struct MapFrameTests {
    private func region(_ latitude: Double, _ longitude: Double, span: Double) throws -> MappedRegion {
        let place = try RegionPlace(latitude: latitude, longitude: longitude, spanMeters: span)
        return MappedRegion(id: UUID(), name: "\(latitude), \(longitude)", place: place)
    }

    private func isClose(_ first: Double, _ second: Double) -> Bool {
        abs(first - second) < 1e-6
    }

    /// Asked from the middle of the frame, so that the 180th meridian is like any other.
    private func isHeld(_ box: MapFrame, by frame: MapFrame) -> Bool {
        let aside = abs((box.longitude - frame.longitude).remainder(dividingBy: 360))
        return frame.south <= box.south + 1e-6 && frame.north >= box.north - 1e-6
            && (frame.longitudeDelta >= 360 - 1e-6
                || aside + box.longitudeDelta / 2 <= frame.longitudeDelta / 2 + 1e-6)
    }

    // MARK: One region

    @Test func oneRegionIsFramedByItsOwnSquareAroundItsPin() throws {
        let jura = try region(60, 5.9, span: 111_319.4917)
        let frame = MapFrame(holding: [jura])
        #expect(isClose(frame.latitude, 60))
        #expect(isClose(frame.longitude, 5.9))
        // A degree of latitude tall. A degree of longitude is half as long at 60° north.
        #expect(abs(frame.latitudeDelta - 1) < 0.0001)
        #expect(abs(frame.longitudeDelta - 2) < 0.0001)
    }

    /// A lookup can find a place a few meters across, and a map of it would show a field.
    @Test func aRegionOfHardlyAnySizeIsShownWithTheLandAroundIt() throws {
        let frame = MapFrame(holding: [try region(0, 5.9, span: 1)])
        #expect(isClose(frame.latitude, 0))
        #expect(isClose(frame.longitude, 5.9))
        #expect(isClose(frame.latitudeDelta * RegionPlace.metersInADegree, 20_000))
        #expect(isClose(frame.longitudeDelta * RegionPlace.metersInADegree, 20_000))
    }

    /// The least a map shows is not added to what it shows anyway.
    @Test func noStarterRegionIsShownSmallerThanItsSquare() throws {
        let spans = try StarterSet.bundled().values.compactMap(\.place?.spanMeters)
        #expect(spans.count == 38)
        #expect(spans.allSatisfy { $0 >= MapFrame.shortestSideMeters })
    }

    // MARK: Several

    @Test func severalRegionsAreHeldWithNothingToSpare() throws {
        let north = try region(50, 3, span: 100_000)
        let south = try region(40, 9, span: 300_000)
        let frame = MapFrame(holding: [north, south])
        #expect(isClose(frame.north, north.place.square.north))
        #expect(isClose(frame.south, south.place.square.south))
        let west = 3 - north.place.square.longitudeDelta / 2
        let east = 9 + south.place.square.longitudeDelta / 2
        #expect(isClose(frame.longitude, (west + east) / 2))
        #expect(isClose(frame.longitudeDelta, east - west))
    }

    @Test func aRegionInsideAnotherChangesNothing() throws {
        let france = try region(46.5, 2.5, span: 1_000_000)
        let jura = try region(46.7, 5.9, span: 120_000)
        let frame = MapFrame(holding: [jura, france])
        #expect(isHeld(france.place.square, by: frame))
        #expect(isClose(frame.latitudeDelta, france.place.square.latitudeDelta))
        #expect(isClose(frame.longitudeDelta, france.place.square.longitudeDelta))
    }

    /// A map of Wisconsin and a place inside it is no nearer to the place than one of
    /// Wisconsin. A map of their pins is.
    @Test func thePinsAloneAreHeldMoreNarrowlyThanTheRegions() throws {
        let wisconsin = try region(43, -89, span: 950_000)
        let place = try region(44, -88, span: 30_000)
        let frame = MapFrame(holdingPinsOf: [wisconsin, place])
        #expect(isClose(frame.latitude, 43.5))
        #expect(isClose(frame.longitude, -88.5))
        #expect(isClose(frame.latitudeDelta, 1))
        #expect(isClose(frame.longitudeDelta, 1))
        #expect(MapFrame(holding: [wisconsin, place]).latitudeDelta > 8)
        #expect(MapFrame(holdingPinsOf: []) == .world)
    }

    @Test func aListOfNoneShowsTheWorld() {
        let frame = MapFrame(holding: [])
        #expect(frame == .world)
        #expect(frame.longitudeDelta == 360)
        #expect(frame.south == -60)
        #expect(frame.north == 75)
    }

    // MARK: The 180th meridian

    /// Fiji and Samoa are ten degrees apart, one on each side of it.
    @Test func neighborsAcrossThe180thMeridianAreFramedTogether() throws {
        let fiji = try region(-17.8, 178, span: 100_000)
        let samoa = try region(-13.8, -172, span: 100_000)
        let frame = MapFrame(holding: [samoa, fiji])
        #expect((10...12).contains(frame.longitudeDelta))
        #expect(abs(frame.longitude - -177) < 0.1)
        #expect(isHeld(fiji.place.square, by: frame))
        #expect(isHeld(samoa.place.square, by: frame))
    }

    @Test func aRegionThatReachesAcrossThe180thMeridianKeepsItsPinInTheMiddle() throws {
        let frame = MapFrame(holding: [try region(0, -179, span: 1_000_000)])
        #expect(isClose(frame.longitude, -179))
        #expect((8...10).contains(frame.longitudeDelta))
    }

    /// The last box comes round the circle over the first ones, and the space between
    /// those is no gap.
    @Test func aRegionComingRoundTheCircleCoversWhatIsThere() throws {
        let wide = try region(0, 175, span: 4_000_000)
        let first = try region(0, -179, span: 100_000)
        let second = try region(0, -170, span: 100_000)
        let frame = MapFrame(holding: [first, second, wide])
        #expect(isClose(frame.longitude, 175))
        #expect(isClose(frame.longitudeDelta, wide.place.square.longitudeDelta))
    }

    /// Its western edge is more than half the circle from its pin, and still meets the
    /// other's eastern one there.
    @Test func aRegionThatGoesMostOfTheWayRoundIsJoinedToWhatItCovers() throws {
        let wide = try region(70, -160, span: 10_700_000)
        let covered = try region(0, 105, span: 100_000)
        let frame = MapFrame(holding: [covered, wide])
        #expect((270...290).contains(wide.place.square.longitudeDelta))
        #expect(isClose(frame.longitudeDelta, wide.place.square.longitudeDelta))
        #expect(isClose(frame.longitude, -160))
    }

    // MARK: The poles

    @Test func aRegionNearThePoleStaysOnTheGlobe() throws {
        for latitude in [89.0, -89.0] {
            let frame = MapFrame(holding: [try region(latitude, 20, span: 1_000_000)])
            #expect(frame.longitudeDelta == 360)
            #expect(frame.latitudeDelta < 10)
            #expect(abs(frame.latitude) + frame.latitudeDelta / 2 <= 90 + 1e-9)
        }
    }

    @Test func aRegionAtThePoleItselfHasAFrame() throws {
        let frame = MapFrame(holding: [try region(90, 0, span: 1)])
        #expect(frame.longitudeDelta == 360)
        #expect(isClose(frame.latitudeDelta * RegionPlace.metersInADegree, 20_000))
        #expect(isClose(frame.latitude + frame.latitudeDelta / 2, 90))
    }

    @Test func aRegionAsWideAsTheEarthIsTheWholeOfIt() throws {
        let frame = MapFrame(holding: [try region(10, 20, span: 40_075_017)])
        #expect(frame.latitudeDelta == 180)
        #expect(frame.longitudeDelta == 360)
        #expect(frame.latitude == 0)
    }

    // MARK: Any list

    /// The narrowest frame has a box at its western edge, so each is tried there.
    private func narrowestWidth(holding boxes: [MapFrame]) -> Double {
        let widths = boxes.map { first in
            boxes.map { box in
                let start = first.longitude - first.longitudeDelta / 2
                let from = (box.longitude - box.longitudeDelta / 2 - start)
                    .truncatingRemainder(dividingBy: 360)
                return (from < -1e-9 ? from + 360 : from) + box.longitudeDelta
            }.max() ?? 0
        }
        return min(widths.min() ?? 0, 360)
    }

    @Test func anyListIsHeldByTheNarrowestFrameThereIsInWhateverOrderItComes() throws {
        var generator = RepeatableGenerator(state: 10)
        for _ in 0..<2000 {
            let regions = try (0..<Int.random(in: 1...6, using: &generator)).map { _ in
                try region(
                    .random(in: -90...90, using: &generator),
                    .random(in: -180...180, using: &generator),
                    span: .random(in: 20_000...6_000_000, using: &generator)
                )
            }
            let squares = regions.map(\.place.square)
            let frame = MapFrame(holding: regions)
            // The first list that fails is enough to go by.
            try #require(squares.allSatisfy { isHeld($0, by: frame) }, "\(regions)")
            try #require(isClose(frame.longitudeDelta, narrowestWidth(holding: squares)), "\(regions)")
            try #require((-90.0...90.0).contains(frame.latitude), "\(regions)")
            try #require((-180.0...180.0).contains(frame.longitude), "\(regions)")
            try #require(MapFrame(holding: regions.shuffled(using: &generator)) == frame, "\(regions)")
        }
    }

    // MARK: The square of a found region

    /// The box Apple's map service gave for Wisconsin, whose point is Madison, in the south.
    @Test func aFoundRegionsSquareIsAroundItsPointAndHoldsItsBox() throws {
        let box = MapFrame(
            latitude: 44.9513, longitude: -89.5695, latitudeDelta: 4.8181, longitudeDelta: 6.6399
        )
        let place = try RegionPlace(latitude: 43.0755, longitude: -89.3831, holding: box)
        #expect(place.latitude == 43.0755)
        #expect(place.longitude == -89.3831)
        // From Madison to the northern edge, and as far to the south.
        let toTheNorth = (44.9513 + 4.8181 / 2 - 43.0755) * RegionPlace.metersInADegree
        #expect(abs(place.spanMeters - 2 * toTheNorth) < 1)
        #expect(isHeld(box, by: MapFrame(holding: [MappedRegion(id: UUID(), name: "", place: place)])))
    }

    @Test func aFoundRegionWiderThanItIsTallHasTheWidthForItsSpan() throws {
        let box = MapFrame(latitude: 60, longitude: 10, latitudeDelta: 1, longitudeDelta: 8)
        let place = try RegionPlace(latitude: 60, longitude: 10, holding: box)
        // Eight degrees at 60° north are four at the equator.
        #expect(abs(place.spanMeters - 4 * RegionPlace.metersInADegree) < 1)
    }

    @Test func aFoundRegionsBoxCanLieAcrossThe180thMeridian() throws {
        let box = MapFrame(latitude: 0, longitude: 179, latitudeDelta: 1, longitudeDelta: 6)
        let place = try RegionPlace(latitude: 0, longitude: -179, holding: box)
        // The point is two degrees east of the middle, and the western edge five away.
        #expect(abs(place.spanMeters - 10 * RegionPlace.metersInADegree) < 1)
    }

    @Test func aPlacesOwnSquareGivesThePlaceBack() throws {
        for original in try StarterSet.bundled().values.compactMap(\.place) {
            let place = try RegionPlace(
                latitude: original.latitude,
                longitude: original.longitude,
                holding: original.square
            )
            #expect(abs(place.spanMeters - original.spanMeters) < 0.001)
        }
    }

    @Test func aFoundRegionIsNeverWiderThanTheEarth() throws {
        let everywhere = MapFrame(latitude: 0, longitude: 0, latitudeDelta: 180, longitudeDelta: 360)
        // From 170 degrees east, the box's far side is most of the way round once more.
        let place = try RegionPlace(latitude: 0, longitude: 170, holding: everywhere)
        #expect(place.spanMeters == RegionPlace.longestSpanMeters)
    }

    /// What MapKit calls an invalid coordinate, and a box with no size.
    @Test func whatIsFoundOffTheGlobeOrWithoutSizeIsRefused() {
        let box = MapFrame(latitude: 0, longitude: 0, latitudeDelta: 1, longitudeDelta: 1)
        #expect(throws: BookError.placeOutOfRange) {
            try RegionPlace(latitude: -180, longitude: -180, holding: box)
        }
        let point = MapFrame(latitude: 46, longitude: 6, latitudeDelta: 0, longitudeDelta: 0)
        #expect(throws: BookError.placeOutOfRange) {
            try RegionPlace(latitude: 46, longitude: 6, holding: point)
        }
    }
}
