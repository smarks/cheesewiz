import Foundation
import Testing

@testable import CheeseWizCore

/// Pins that touch are joined into one with a count.
struct PinGroupTests {
    private let pinSize = 28.0
    /// A phone that shows half the earth.
    private let widestScale = 800.0

    private func region(_ latitude: Double, _ longitude: Double) throws -> MappedRegion {
        let place = try RegionPlace(latitude: latitude, longitude: longitude, spanMeters: 100_000)
        return MappedRegion(id: UUID(), name: "\(latitude), \(longitude)", place: place)
    }

    private func groups(of regions: [MappedRegion], scale: Double) -> [PinGroup] {
        PinGroup.groups(of: regions, pointsAcrossTheEarth: scale, pinSize: pinSize)
    }

    private func isClose(_ first: Double, _ second: Double) -> Bool {
        abs((first - second).remainder(dividingBy: 360)) < 1e-6
    }

    @Test func aRegionAloneIsPinnedWhereItIs() throws {
        let jura = try region(46.7, 5.9)
        let group = try #require(groups(of: [jura], scale: widestScale).first)
        #expect(group.regions == [jura])
        #expect(isClose(group.latitude, 46.7))
        #expect(isClose(group.longitude, 5.9))
        #expect(groups(of: [], scale: widestScale).isEmpty)
    }

    /// At the equator, 360 points to the earth are one to a degree.
    @Test func twoPinsAreOneUntilTheyNoLongerTouch() throws {
        let west = try region(0, 10)
        let east = try region(0, 20)
        let joined = groups(of: [west, east], scale: 360 * 2.79)
        #expect(joined.map(\.regions) == [[west, east]])
        #expect(isClose(joined[0].latitude, 0))
        #expect(isClose(joined[0].longitude, 15))
        #expect(groups(of: [west, east], scale: 360 * 2.81).map(\.regions) == [[west], [east]])
    }

    /// The middle of all of them, and not of the last two joined.
    @Test func aJoinedPinIsInTheMiddleOfEveryRegionItStandsFor() throws {
        let regions = try [region(0, 0), region(0, 1), region(0, 8)]
        let joined = groups(of: regions, scale: 360)
        #expect(joined.map(\.regions) == [regions])
        #expect(isClose(joined[0].longitude, 3))
    }

    @Test func neighborsAcrossThe180thMeridianAreJoinedThere() throws {
        let fiji = try region(0, 178)
        let samoa = try region(0, -172)
        let joined = groups(of: [samoa, fiji], scale: 360)
        #expect(joined.map(\.regions) == [[samoa, fiji]])
        #expect(isClose(joined[0].longitude, -177))
    }

    @Test func regionsOnOneSpotAreNeverParted() throws {
        let jura = try region(46.7, 5.9)
        let again = try region(46.7, 5.9)
        #expect(groups(of: [jura, again], scale: 1e9).map(\.regions) == [[jura, again]])
    }

    /// Joining moves a pin, and can bring it up against another.
    @Test func noTwoPinsTouchAndNoRegionIsLostWhateverTheListAndTheScale() throws {
        var generator = RepeatableGenerator(state: 10)
        for _ in 0..<300 {
            let regions = try (0..<Int.random(in: 1...25, using: &generator)).map { _ in
                try region(
                    .random(in: -80...80, using: &generator),
                    .random(in: -180...180, using: &generator)
                )
            }
            let scale = Double.random(in: 200...3000, using: &generator)
            let found = groups(of: regions, scale: scale)
            // The first list that fails is enough to go by.
            try #require(Set(found.flatMap(\.id)) == Set(regions.map(\.id)))
            try #require(found.flatMap(\.regions).count == regions.count)
            let pins = try found.map { try region($0.latitude, $0.longitude) }
            try #require(groups(of: pins, scale: scale).count == found.count, "\(regions)")
            for group in found {
                try #require(group.regions == regions.filter { group.regions.contains($0) })
            }
        }
    }

    /// What made the joining necessary: at the scale the Atlas opens with on a phone, most
    /// of the starter regions lie in one pile.
    @Test func theStarterRegionsMakeAFewPinsOnAPhone() throws {
        let regions = try StarterSet.bundled().values.compactMap { value in
            value.place.map { MappedRegion(id: UUID(), name: value.name, place: $0) }
        }
        let found = groups(of: regions, scale: widestScale)
        #expect(found.count < regions.count / 2)
        #expect(found.count > 5)
        #expect(groups(of: regions, scale: 1e7).count == regions.count)
    }
}
