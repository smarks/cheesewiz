import CheeseWizCore
import MapKit
import SwiftUI
import Testing

@testable import CheeseWiz

/// What a map does when it is given regions, resized, moved and pressed. No map is drawn:
/// `rest` stands for the map, which says where it has come to rest.
@MainActor
struct MapFramingTests {
    private let savoie = MappedRegion.made("Savoie, France", 45.8, 6.5, span: 167_000)
    private let brie = MappedRegion.made("Brie, France", 48.85, 3.1, span: 120_000)
    private let oaxaca = MappedRegion.made("Oaxaca, Mexico", 17.1, -96.7, span: 603_000)
    private let size = CGSize(width: 390, height: 390)

    private func framing(of regions: [MappedRegion], in size: CGSize? = nil) -> MapFraming {
        var framing = MapFraming()
        framing.pin(regions)
        framing.resize(to: size ?? self.size)
        return framing
    }

    /// Where the reader has moved the map to: a corner of the sea, close by.
    private let elsewhere = MKMapRect(x: 1000, y: 1000, width: 1e6, height: 1e6)

    /// Whether the map is sent where the pin of the region is in the middle of the room
    /// its insets leave: those of the Atlas, or clear of the corners when it goes closer.
    /// From north to south it is the region's square that is in the middle, and on a flat
    /// map the pin is a point or two south of the middle of that.
    private func isOver(
        _ region: MappedRegion,
        _ framing: MapFraming,
        insets: MapInsets = .pins,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> Bool {
        _ = try #require(framing.position, sourceLocation: sourceLocation)
        let inSight = try #require(framing.inSight, sourceLocation: sourceLocation)
        let pin = inSight.place(of: region.coordinate, inViewOfWidth: framing.size.width)
        let room = insets.room(in: framing.size)
        return abs(pin.x - framing.size.width / 2) < 0.01
            && (0..<3).contains(pin.y - (insets.top + room.height / 2))
    }

    private func regions(of pins: [ShownPin]) -> [[MappedRegion]] { pins.map(\.group.regions) }

    // MARK: Framing all the regions

    /// By its camera: by a rectangle, MapKit does not go out far enough.
    @Test func theMapOpensOnItsRegionsOnceItHasASize() throws {
        var framing = MapFraming()
        framing.pin([savoie])
        #expect(framing.position == nil)
        #expect(framing.pins.isEmpty)
        framing.resize(to: size)
        #expect(try isOver(savoie, framing))
        #expect(framing.position?.camera != nil)
        #expect(regions(of: framing.pins) == [[savoie]])
        #expect(!framing.canShowAll)
    }

    @Test func otherRegionsAreFramedWhereverTheReaderHasMovedTheMap() throws {
        var framing = framing(of: [savoie])
        framing.pin([oaxaca])
        #expect(try isOver(oaxaca, framing))
        framing.rest(showing: elsewhere, movedByReader: true)
        framing.pin([savoie])
        #expect(try isOver(savoie, framing))
        #expect(!framing.canShowAll)
    }

    @Test func theRegionsTooFarAwayAreToldApart() {
        let waikato = MappedRegion.made("Waikato, New Zealand", -37.8, 175.3)
        #expect(framing(of: [savoie, waikato, brie]).leftOut == [waikato])
        #expect(framing(of: [savoie, oaxaca, brie]).leftOut.isEmpty)
    }

    /// A map 366 points wide and 132 high shows Denmark, the south of France and Greece
    /// between its insets. Cyprus is left out, and 9 points below Greece: its own pin would
    /// be cut off by the lower edge, and joined with that of Greece it would count as shown.
    /// Waikato, out of sight, keeps its pin for a reader who goes there.
    @Test func aRegionLeftOutHasNoPinWhereItWouldBeInSight() throws {
        let aveyron = MappedRegion.made("Aveyron, France", 44.1, 2.8, span: 188_000)
        let greece = MappedRegion.made("Greece", 38.5, 22.4, span: 1_270_000)
        let cyprus = MappedRegion.made("Cyprus", 35.05, 33.2, span: 254_000)
        let denmark = MappedRegion.made("Denmark", 56, 10, span: 692_000)
        let waikato = MappedRegion.made("Waikato, New Zealand", -37.8, 175.3)
        var framing = framing(
            of: [aveyron, greece, cyprus, denmark, waikato],
            in: CGSize(width: 366, height: 132)
        )
        framing.frame(insets: .ofPage(tallestName: nil))
        #expect(framing.leftOut == [cyprus, waikato])
        #expect(regions(of: framing.pins) == [[aveyron], [greece], [denmark], [waikato]])
        #expect(framing.regionsInSight == [aveyron, greece, denmark])
        // Gone to, it has its pin, and so has every other region.
        framing.bringIntoSight(cyprus)
        #expect(framing.canShowAll)
        #expect(Set(framing.pins.flatMap(\.group.regions)).count == 5)
        #expect(framing.regionsInSight.contains(cyprus))
        // And where the reader leaves the map.
        framing.showAll()
        #expect(framing.pins.count == 4)
        framing.rest(showing: try #require(framing.inSight), movedByReader: true)
        #expect(regions(of: framing.pins) == [[aveyron], [greece, cyprus], [denmark], [waikato]])
    }

    /// The map of a page leaves out what its page has decided, and keeps its pins clear of
    /// the corners from the start.
    @Test func aMapOpensOnTheRegionsItsOwnerHasChosen() throws {
        var framing = framing(of: [savoie, oaxaca])
        framing.frame(holding: [oaxaca], insets: .ofPage(tallestName: 16))
        #expect(framing.leftOut == [savoie])
        #expect(try isOver(oaxaca, framing, insets: .ofPage(tallestName: 16)))
        #expect(framing.regionsInSight == [oaxaca])
    }

    // MARK: Changing size

    private static let sizes = [
        CGSize(width: 180, height: 220), CGSize(width: 600, height: 420),
        CGSize(width: 366, height: 200), CGSize(width: 366, height: 560),
        CGSize(width: 740, height: 200), CGSize(width: 221, height: 270),
        CGSize(width: 180, height: 220),
    ]

    /// Opened on all its regions, gone closer to a joined pin, and with names on its pins:
    /// after each change of size the map is where a new map of that size would be.
    @Test(arguments: [false, true], [false, true])
    func aMapThatHasChangedSizeShowsWhatANewOneWould(isParted: Bool, isNamed: Bool) throws {
        let all = [savoie, brie, oaxaca]
        func made(in size: CGSize) throws -> MapFraming {
            var framing = framing(of: all, in: size)
            if isNamed {
                let names = Dictionary(uniqueKeysWithValues: all.map { ($0.id, name) })
                framing.frame(insets: .ofPage(tallestName: name.height), sizesOfNames: names)
            }
            if isParted {
                // The two as one pin, as they are on a small map.
                let joined = PinGroup.groups(of: [savoie, brie], pointsAcrossTheEarth: 100, pinSize: 28)
                let isParted = framing.part(try #require(joined.first))
                try #require(isParted)
            }
            return framing
        }
        var changed = try made(in: Self.sizes[0])
        for size in Self.sizes.dropFirst() {
            changed.resize(to: size)
            let fresh = try made(in: size)
            #expect(changed.position == fresh.position, "\(size)")
            #expect(changed.position != nil)
            #expect(regions(of: changed.pins) == regions(of: fresh.pins), "\(size)")
            #expect(changed.pins.map(\.name) == fresh.pins.map(\.name), "\(size)")
            #expect(changed.regionsInSight == fresh.regionsInSight, "\(size)")
            #expect(changed.canShowAll == isParted)
        }
    }

    /// The reader's map keeps its middle and its scale, as MapKit does with a map that
    /// nobody sends anywhere.
    @Test func aMapTheReaderMovedShowsTheSameMiddleAtAnotherSize() throws {
        var framing = framing(of: [savoie, brie])
        let opening = try #require(framing.opening).rect
        let moved = opening.offsetBy(dx: opening.width / 4, dy: 0)
        framing.rest(showing: moved, movedByReader: true)
        framing.resize(to: CGSize(width: 780, height: 130))
        let inSight = try #require(framing.inSight)
        #expect(abs(inSight.midX - moved.midX) < 1)
        #expect(abs(inSight.midY - moved.midY) < 1)
        #expect(abs(inSight.height - moved.height / 3) < 1)
        #expect(abs(inSight.width - 2 * moved.width) < 1)
        #expect(framing.position == nil)
    }

    /// A map that is sent somewhere while it changes its size gets there at its old size,
    /// and then keeps the scale. Here it says that it rests showing twice as much.
    @Test func aMapThatRestsWhereItWasNotSentIsSentThereAgain() throws {
        var framing = framing(of: [savoie, brie])
        let sent = try #require(framing.position?.camera)
        let wanted = try #require(framing.inSight)
        framing.rest(showing: wanted, movedByReader: false)
        #expect(framing.position?.camera == sent)

        let elsewhere = wanted.insetBy(dx: -wanted.width / 2, dy: -wanted.height / 2)
        framing.rest(showing: elsewhere, movedByReader: false)
        let again = try #require(framing.position?.camera)
        // Another value, so that the map is told, and the same place to a hair.
        #expect(again != sent)
        #expect(again.centerCoordinate.latitude == sent.centerCoordinate.latitude)
        #expect(abs(again.distance / sent.distance - 1) < 1e-8)
        #expect(!framing.canShowAll)
        // Resting where it was sent from, it has not moved for the sending: a map that
        // cannot get there is left where it is.
        framing.rest(showing: elsewhere, movedByReader: false)
        #expect(framing.position?.camera == again)
        // It can rest somewhere else again before it has its new size, and is sent again
        // each time, with another value: eight times in all, so that it ends.
        var sendings = [sent, again]
        for step in 1...9 {
            let farther = elsewhere.offsetBy(dx: Double(step) * wanted.width, dy: 0)
            framing.rest(showing: farther, movedByReader: false)
            sendings.append(try #require(framing.position?.camera))
        }
        #expect(Set(sendings.map(\.distance)).count == 9)
        #expect(sendings[10] == sendings[9] && sendings[9] == sendings[8])
        #expect(abs(sendings[10].distance / sent.distance - 1) < 1e-7)

        // At another size it is sent afresh, and again if it has to be.
        framing.resize(to: CGSize(width: 200, height: 300))
        let resized = try #require(framing.position?.camera)
        #expect(resized == MapCamera(showing: try #require(framing.inSight)))
        framing.rest(showing: elsewhere, movedByReader: false)
        #expect(framing.position?.camera != resized)
    }

    /// Half a point of the view is near enough.
    @Test func aMapThatRestsWithinHalfAPointOfWhereItWasSentIsThere() throws {
        var framing = framing(of: [savoie, brie])
        let sent = try #require(framing.position)
        let wanted = try #require(framing.inSight)
        let aPoint = wanted.width / 390
        framing.rest(showing: wanted.offsetBy(dx: 0.4 * aPoint, dy: -0.4 * aPoint), movedByReader: false)
        #expect(framing.position == sent)
        // The same place, told from the other side of the 180th meridian.
        framing.rest(showing: wanted.offsetBy(dx: MKMapRect.world.width, dy: 0), movedByReader: false)
        #expect(framing.position == sent)
        framing.rest(showing: wanted.offsetBy(dx: 0.6 * aPoint, dy: 0), movedByReader: false)
        #expect(framing.position != sent)
    }

    // MARK: Moved by the reader

    @Test func aMapTheReaderMovesStaysThere() {
        var framing = framing(of: [savoie])
        framing.rest(showing: elsewhere, movedByReader: true)
        #expect(framing.position == nil)
        framing.resize(to: CGSize(width: 200, height: 200))
        #expect(framing.position == nil)
        #expect(framing.regionsInSight.isEmpty)
        #expect(framing.pins.count == 1)
    }

    @Test func aMovedMapGoesBackToAllRegionsWhenAsked() throws {
        var framing = framing(of: [savoie])
        framing.rest(showing: elsewhere, movedByReader: true)
        #expect(framing.canShowAll)
        framing.showAll()
        #expect(!framing.canShowAll)
        #expect(try isOver(savoie, framing))
    }

    @Test func aMapWithNoRegionHasNoneToGoBackTo() {
        var framing = framing(of: [])
        framing.rest(showing: elsewhere, movedByReader: true)
        #expect(!framing.canShowAll)
    }

    /// A map that the app has sent somewhere says where it has come to rest too.
    @Test func aMapThatComesToRestWhereItWasSentIsNotTheReaders() throws {
        var framing = framing(of: [savoie])
        framing.rest(showing: elsewhere, movedByReader: false)
        #expect(try isOver(savoie, framing))
        #expect(!framing.canShowAll)
    }

    // MARK: Held still

    /// Made small on its page, a map that was moved could not be moved back.
    @Test func aMovedMapThatIsHeldStillShowsAllItsRegions() throws {
        var framing = framing(of: [savoie])
        framing.rest(showing: elsewhere, movedByReader: true)
        framing.hold(still: true)
        #expect(try isOver(savoie, framing))
        #expect(!framing.canShowAll)
    }

    @Test func aStillMapThatComesToRestLateIsNotTheReaders() throws {
        var framing = framing(of: [savoie])
        framing.hold(still: true)
        framing.rest(showing: elsewhere, movedByReader: true)
        #expect(try isOver(savoie, framing))
        #expect(!framing.canShowAll)
    }

    @Test func aMapThatIsLetGoIsTheReadersToMove() {
        var framing = framing(of: [savoie])
        framing.hold(still: true)
        framing.hold(still: false)
        #expect(framing.position != nil)
        framing.rest(showing: elsewhere, movedByReader: true)
        #expect(framing.position == nil)
        #expect(framing.canShowAll)
    }

    /// Pressing a joined pin moves a still map too, and there is a way back.
    @Test func theJoinedPinsOfAStillMapCanBeParted() throws {
        var framing = framing(of: [savoie, brie, oaxaca])
        framing.hold(still: true)
        let isParted = framing.part(try #require(framing.pins.first).group)
        #expect(isParted)
        #expect(framing.canShowAll)
    }

    // MARK: Going closer

    @Test func aRegionOutOfSightIsGoneTo() throws {
        var framing = framing(of: [savoie, oaxaca])
        framing.rest(showing: elsewhere, movedByReader: true)
        framing.bringIntoSight(oaxaca)
        #expect(try isOver(oaxaca, framing, insets: .pins.clearOfTheCorners))
        #expect(framing.canShowAll)
        framing.showAll()
        #expect(framing.regionsInSight == [savoie, oaxaca])
        #expect(!framing.canShowAll)
    }

    @Test func aRegionInSightNeedsNoMove() throws {
        var framing = framing(of: [savoie, oaxaca])
        let before = framing.position
        framing.bringIntoSight(oaxaca)
        #expect(framing.position == before)
        #expect(!framing.canShowAll)
    }

    /// Fiji and Samoa, either side of the 180th meridian, on a map that shows both.
    @Test func aRegionAcrossTheDateLineIsInSightToo() {
        let fiji = MappedRegion.made("Fiji", -17.8, 178, span: 300_000)
        let samoa = MappedRegion.made("Samoa", -13.8, -172, span: 200_000)
        var framing = framing(of: [fiji, samoa])
        #expect(framing.regionsInSight == [fiji, samoa])
        for region in [fiji, samoa] {
            framing.bringIntoSight(region)
            #expect(!framing.canShowAll)
        }
    }

    @Test func pinsAreJoinedByTheScaleTheMapHas() throws {
        var framing = framing(of: [savoie, brie, oaxaca])
        let opening = try #require(framing.opening).rect
        #expect(regions(of: framing.pins) == [[savoie, brie], [oaxaca]])
        framing.rest(
            showing: opening.insetBy(dx: opening.width * 0.45, dy: opening.height * 0.45),
            movedByReader: true
        )
        #expect(regions(of: framing.pins) == [[savoie], [brie], [oaxaca]])
    }

    @Test func aJoinedPinIsPartedByGoingToItsRegions() throws {
        var framing = framing(of: [savoie, brie, oaxaca])
        let before = try #require(framing.position?.camera)
        let joined = try #require(framing.pins.first).group
        let isParted = framing.part(joined)
        #expect(isParted)
        let after = try #require(framing.position?.camera)
        #expect(after.distance < before.distance / 5)
        #expect((45...50).contains(after.centerCoordinate.latitude))
        #expect((3...7).contains(after.centerCoordinate.longitude))
        #expect(framing.canShowAll)
        #expect(framing.regionsInSight == [savoie, brie])
    }

    /// Wisconsin and a place inside it. A map that holds the whole of Wisconsin is no
    /// nearer to the place than the one it comes from, and pressing the pin would do
    /// nothing.
    @Test func aRegionInsideAnotherIsPartedFromIt() throws {
        let wisconsin = MappedRegion.made("Wisconsin", 43.07, -89.4, span: 954_000)
        let place = MappedRegion.made("Place", 43.2, -89.2, span: 20_000)
        var framing = framing(of: [wisconsin, place])
        let joined = try #require(framing.pins.first).group
        #expect(joined.regions == [wisconsin, place])
        let isParted = framing.part(joined)
        #expect(isParted)
        let distance = try #require(framing.position?.camera).distance
        // Nearer than half a degree from side to side.
        #expect(distance < 200_000)
    }

    @Test func twoRegionsOnOneSpotAndARegionAloneAreNotParted() throws {
        let again = MappedRegion.made("Savoie", 45.8, 6.5, span: 20_000)
        var framing = framing(of: [savoie, again, oaxaca])
        let before = framing.position
        for pin in framing.pins {
            let isParted = framing.part(pin.group)
            #expect(!isParted)
        }
        #expect(framing.position == before)
        #expect(!framing.canShowAll)
    }

    /// Pressed as long as there is a joined pin, the map of the starter regions ends with
    /// every region on its own.
    @Test func everyStarterRegionCanBeReachedThroughItsPins() throws {
        let regions = try Atlas.ofTheStarters().pins.map(\.region)
        func reach(_ regions: [MappedRegion], steps: Int) throws {
            try #require(steps < 10, "\(regions.map(\.name))")
            var framing = framing(of: regions)
            for pin in framing.pins where pin.group.regions.count > 1 {
                let isParted = framing.part(pin.group)
                try #require(isParted, "\(pin.group.regions.map(\.name))")
                try reach(pin.group.regions, steps: steps + 1)
            }
        }
        try reach(regions, steps: 0)
    }

    /// Show all regions comes up in one top corner when a joined pin is pressed, and a page
    /// has its own button in the other. Every pair of starter regions that is one pin beside
    /// a third region far away, on the small map of a phone's page and in its Atlas.
    @Test(arguments: [CGSize(width: 370, height: 200), CGSize(width: 400, height: 387)])
    func afterAJoinedPinIsPressedNoPinIsUnderAButton(size: CGSize) throws {
        let regions = try Atlas.ofTheStarters().pins.map(\.region)
        let map = CGRect(origin: .zero, size: size)
        let clear = map.divided(atDistance: MapInsets.corners, from: .minYEdge).remainder
        var pressed = 0
        for first in regions.indices {
            for second in regions.indices.dropFirst(first + 1) {
                var framing = framing(of: [regions[first], regions[second], oaxaca], in: size)
                guard let joined = framing.pins.first(where: { $0.group.regions.count == 2 }),
                    framing.part(joined.group)
                else { continue }
                pressed += 1
                let inSight = try #require(framing.inSight)
                #expect(framing.regionsInSight.count >= 2)
                for pin in framing.pins where framing.regionsInSight.contains(pin.group.regions[0]) {
                    let frame = inSight.frameOfPin(at: pin.group.coordinate, inViewOfWidth: size.width)
                    try #require(
                        clear.insetBy(dx: -0.01, dy: -0.01).contains(frame),
                        "\(pin.group.regions.map(\.name)) at \(frame)"
                    )
                }
            }
        }
        #expect(pressed > 200)
    }

    // MARK: Names on the pins

    private let name = CGSize(width: 96, height: 16)

    private func named(_ regions: [MappedRegion], in size: CGSize) -> MapFraming {
        var framing = framing(of: regions, in: size)
        let names = Dictionary(uniqueKeysWithValues: regions.map { ($0.id, name) })
        framing.frame(insets: .ofPage(tallestName: name.height), sizesOfNames: names)
        return framing
    }

    /// A joined pin shows its count. Pressed, it parts into pins that are named: the names
    /// are those of what is in sight now.
    @Test func everyPinOnItsOwnCarriesItsNameWhereverTheMapGoes() throws {
        var framing = named([savoie, brie, oaxaca], in: CGSize(width: 366, height: 200))
        #expect(regions(of: framing.pins) == [[savoie, brie], [oaxaca]])
        #expect(framing.pins.map { $0.name != nil } == [false, true])
        let isParted = framing.part(framing.pins[0].group)
        #expect(isParted)
        #expect(regions(of: framing.pins) == [[savoie], [brie], [oaxaca]])
        // Oaxaca is out of sight.
        #expect(framing.pins.map { $0.name != nil } == [true, true, false])
        #expect(framing.regionsInSight == [savoie, brie])
        framing.showAll()
        #expect(framing.pins.map { $0.name != nil } == [false, true])
    }

    /// Three pins side by side, 40 points from one to the next, with names 96 points wide.
    /// One name stands under its pin and one over, and the third has no place: the two
    /// nearest pins are joined. Without names they are three pins.
    @Test func pinsTooNearForTheirNamesAreJoined() throws {
        let western = MappedRegion.made("Western", 0, -4, span: 10_000)
        let middle = MappedRegion.made("Middle", 0, 0, span: 10_000)
        let eastern = MappedRegion.made("Eastern", 0, 4, span: 10_000)
        let far = MappedRegion.made("Far", 0, 30, span: 10_000)
        let size = CGSize(width: 368, height: 170)
        var framing = named([western, middle, eastern, far], in: size)
        #expect(regions(of: framing.pins) == [[western, middle], [eastern], [far]])
        #expect(framing.pins.map { $0.name != nil } == [false, true, true])
        framing.frame(insets: .ofPage(tallestName: nil), sizesOfNames: nil)
        #expect(regions(of: framing.pins) == [[western], [middle], [eastern], [far]])
    }

    /// Pressed as long as there is a joined pin, a map whose pins carry names ends with
    /// every region on a pin of its own, with its name: on the small map of a phone's page,
    /// and with names of three lines in large text. The one name that can be wanting is of
    /// a pin that has the pin of a region the map did not go to beside it, which is rare.
    @Test(arguments: [
        (CGSize(width: 330, height: 170), CGSize(width: 150, height: 16)),
        (CGSize(width: 330, height: 244), CGSize(width: 180, height: 46)),
        (CGSize(width: 160, height: 170), CGSize(width: 132, height: 16)),
    ])
    func everyRegionCanBeReachedThroughPinsWithNames(size: CGSize, name: CGSize) throws {
        var pressed = 0
        var unnamed: [String] = []
        var crowded = 0
        func reach(_ pin: PinGroup?, of regions: [MappedRegion], steps: Int) throws {
            try #require(steps < 10, "\(regions.map(\.name))")
            var framing = framing(of: regions, in: size)
            let names = Dictionary(uniqueKeysWithValues: regions.map { ($0.id, name) })
            framing.frame(insets: .ofPage(tallestName: name.height), sizesOfNames: names)
            if let pin {
                let isParted = framing.part(pin)
                try #require(isParted, "\(pin.regions.map(\.name)) of \(regions.map(\.name))")
                pressed += 1
            }
            // The regions the map is framed on now: those of the pin, or all it holds.
            let framed = Set((pin?.regions ?? framing.regionsInSight).map(\.id))
            // The pin of another region can be in sight there too, and in the way of a name.
            let inSight = try #require(framing.inSight)
            let reached = CGRect(origin: .zero, size: size).insetBy(dx: -14, dy: -14)
            let othersAreInSight = framing.pins.contains { other in
                framed.isDisjoint(with: other.id)
                    && reached.contains(inSight.place(of: other.group.coordinate, inViewOfWidth: size.width))
            }
            for shown in framing.pins where !framed.isDisjoint(with: shown.id) {
                let members = shown.group.regions
                if members.count == 1 {
                    if shown.name == nil, othersAreInSight {
                        crowded += 1
                    } else if shown.name == nil {
                        unnamed.append("\(members[0].name) of \((pin?.regions ?? regions).map(\.name))")
                    }
                } else if Set(members.map(\.latitude)).count > 1 {
                    // Two regions on one spot stay one pin.
                    try reach(shown.group, of: regions, steps: steps + 1)
                }
            }
        }
        for regions in try MapArrangementTests.lists() where regions.count > 2 {
            try reach(nil, of: regions, steps: 0)
        }
        #expect(pressed > 10)
        #expect(unnamed.isEmpty, "\(unnamed.count) of \(pressed): \(unnamed.prefix(6))")
        #expect(crowded <= 2, "\(crowded) of \(pressed)")
    }

    /// The names of all the pins of the starter regions, at every scale the Atlas would
    /// show them in: whole on the map, under its buttons nowhere, and on no pin or name.
    @Test func namesNeverLieOnAPinOrOnEachOther() throws {
        let regions = try Atlas.ofTheStarters().pins.map(\.region)
        let size = CGSize(width: 366, height: 300)
        var framing = named(regions, in: size)
        func check() throws {
            let inSight = try #require(framing.inSight)
            let pins = framing.pins
            let frames = pins.map { inSight.frameOfPin(at: $0.group.coordinate, inViewOfWidth: size.width) }
            var names: [CGRect] = []
            for (pin, frame) in zip(pins, frames) {
                guard let offset = pin.name else { continue }
                names.append(
                    CGRect(
                        x: frame.midX + offset.width - name.width / 2,
                        y: frame.midY + offset.height - name.height / 2,
                        width: name.width,
                        height: name.height
                    )
                )
            }
            // To half a point, which the arithmetic is allowed.
            let allowed = CGRect(
                x: 0,
                y: MapInsets.corners - 0.5,
                width: size.width,
                height: size.height - MapInsets.corners + 0.5
            )
            for (index, name) in names.enumerated() {
                try #require(allowed.contains(name), "\(name)")
                try #require(!names.indices.contains { $0 != index && names[$0].intersects(name) })
                try #require(frames.count(where: name.intersects) == 0)
            }
        }
        try check()
        #expect(framing.pins.contains { $0.name != nil })
        for _ in 0..<10 {
            guard let joined = framing.pins.first(where: { $0.group.regions.count > 1 }) else { break }
            guard framing.part(joined.group) else { break }
            try check()
        }
    }
}
