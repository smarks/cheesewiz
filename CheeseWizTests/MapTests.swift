import CheeseWizCore
import MapKit
import Testing

@testable import CheeseWiz

/// What the maps work out before they draw. None is drawn here: a map that is drawn asks
/// Apple's servers for its tiles.
@MainActor
struct MapTests {
    private let savoie = MappedRegion.made("Savoie, France", 45.8, 6.5, span: 167_000)
    private let brie = MappedRegion.made("Brie, France", 48.85, 3.1, span: 120_000)

    // MARK: The frame on MapKit's flat map

    @Test func aFrameOnTheFlatMapHasItsEdgesWhereItsDegreesAre() {
        let frame = MapFrame(latitude: 60, longitude: 10, latitudeDelta: 20, longitudeDelta: 40)
        let rect = frame.mapRect
        let northWest = MKMapPoint(x: rect.minX, y: rect.minY).coordinate
        let southEast = MKMapPoint(x: rect.maxX, y: rect.maxY).coordinate
        #expect(abs(northWest.latitude - 70) < 0.001)
        #expect(abs(northWest.longitude - -10) < 0.001)
        #expect(abs(southEast.latitude - 50) < 0.001)
        #expect(abs(southEast.longitude - 30) < 0.001)
    }

    @Test func aFrameAcrossThe180thMeridianStaysWhole() {
        let fiji = MappedRegion.made("Fiji", -17.8, 178, span: 300_000)
        let samoa = MappedRegion.made("Samoa", -13.8, -172, span: 200_000)
        let rect = MapFrame(holding: [fiji, samoa]).mapRect
        #expect(rect.spans180thMeridian)
        #expect(rect.width < MKMapRect.world.width / 20)
        #expect(rect.contains(MKMapPoint(fiji.coordinate)))
        #expect(rect.contains(MKMapPoint(samoa.coordinate)))
    }

    @Test(arguments: [90.0, -90])
    func aFrameAtAPoleStopsWhereTheFlatMapDoes(pole: Double) {
        // All of it lies beyond the edge, so it is a line on the flat map.
        let frame = MapFrame(holding: [.made("Pole", pole, 0, span: 100_000)])
        #expect(frame.mapRect.minY >= MKMapRect.world.minY)
        #expect(frame.mapRect.maxY <= MKMapRect.world.maxY)
        // What the camera is given has a size all the same.
        let filled = frame.mapRect(filling: CGSize(width: 300, height: 200), insets: .pins)
        #expect(filled.width > 0)
        #expect(filled.height > 0)
    }

    /// The box is in the middle of the room the insets leave, and as large as fits there:
    /// it touches the room at two sides, and is inside it at the others.
    @Test(arguments: [CGSize(width: 400, height: 120), CGSize(width: 100, height: 400)])
    func aFrameFillsTheRoomInsideTheInsets(size: CGSize) {
        let insets = MapInsets(top: 60, bottom: 30, side: 10)
        let frame = MapFrame(holding: [savoie, brie])
        let box = frame.mapRect
        let filled = frame.mapRect(filling: size, insets: insets)
        #expect(abs(filled.width / filled.height - size.width / size.height) < 0.001)
        let points = size.width / filled.width
        let left = (box.minX - filled.minX) * points
        let right = (filled.maxX - box.maxX) * points
        let above = (box.minY - filled.minY) * points
        let under = (filled.maxY - box.maxY) * points
        #expect(abs(left - right) < 0.001)
        #expect(abs((above - 60) - (under - 30)) < 0.001)
        #expect(abs(min(left - 10, above - 60)) < 0.001)
        #expect(max(left - 10, above - 60) > 1)
    }

    @Test func aViewWithNoRoomInsideItsInsetsGetsTheBareFrame() {
        let frame = MapFrame(holding: [savoie])
        let filled = frame.mapRect(filling: CGSize(width: 20, height: 300), insets: .pins)
        #expect(MKMapRectEqualToRect(filled, frame.mapRect))
    }

    /// The corners are 48 points high and a pin is 28 wide.
    @Test func insetsClearOfTheCornersKeepAPinWholeUnderTheButtons() {
        #expect(MapInsets.pins == MapInsets(top: 14, bottom: 14, side: 14))
        #expect(MapInsets.pins.clearOfTheCorners == MapInsets(top: 62, bottom: 14, side: 14))
        #expect(MapInsets.ofPage(tallestName: nil) == MapInsets(top: 62, bottom: 14, side: 14))
        // Under the lowest pin: 2 points, the name, and 2 more to the edge.
        let named = MapInsets.ofPage(tallestName: 16)
        #expect(named == MapInsets(top: 62, bottom: 34, side: 14))
        #expect(named.room(in: CGSize(width: 200, height: 196)) == CGSize(width: 172, height: 100))
        // Gone closer, over the highest pin as well: 2 points and the name.
        #expect(named.closer(tallestName: 16) == MapInsets(top: 80, bottom: 34, side: 14))
        #expect(MapInsets.pins.closer(tallestName: nil) == MapInsets(top: 62, bottom: 14, side: 14))
    }

    @Test func aPlaceIsToldTheShortWayRoundFromTheMiddleOfTheView() {
        let world = MKMapRect.world.width
        // A view 400 points wide that shows a tenth of the earth, with the 180th meridian
        // in the middle of it.
        let rect = MKMapRect(x: 0.95 * world, y: 0.4 * world, width: 0.1 * world, height: 0.1 * world)
        let east = rect.place(of: CLLocationCoordinate2D(latitude: 0, longitude: -171), inViewOfWidth: 400)
        let west = rect.place(of: CLLocationCoordinate2D(latitude: 0, longitude: 171), inViewOfWidth: 400)
        #expect(abs(east.x - 300) < 0.001)
        #expect(abs(west.x - 100) < 0.001)
        #expect(abs(east.y - 400) < 0.001)
    }

    // MARK: Show in Maps

    @Test func mapsIsAskedForEveryRegionByNameAndForTheFrameOfThemAll() throws {
        let request = try #require(MapsRequest(showing: [savoie, brie]))
        #expect(request.items.map(\.name) == ["Savoie, France", "Brie, France"])
        #expect(request.items.map(\.placemark.coordinate.latitude) == [45.8, 48.85])
        #expect(request.items.map(\.placemark.coordinate.longitude) == [6.5, 3.1])

        let frame = MapFrame(holding: [savoie, brie])
        let center = try #require(request.options[MKLaunchOptionsMapCenterKey] as? NSValue)
        #expect(center.mkCoordinateValue.latitude == frame.latitude)
        #expect(center.mkCoordinateValue.longitude == frame.longitude)
        let span = try #require(request.options[MKLaunchOptionsMapSpanKey] as? NSValue)
        #expect(span.mkCoordinateSpanValue.latitudeDelta == frame.latitudeDelta)
        #expect(span.mkCoordinateSpanValue.longitudeDelta == frame.longitudeDelta)
    }

    /// The button is disabled when there is no request.
    @Test func mapsIsNotAskedForNoRegion() {
        #expect(MapsRequest(showing: []) == nil)
    }

    // MARK: What is said beside a map

    @Test func aMapThatShowsEveryRegionSaysNothingMore() {
        #expect(RegionMap(regions: [savoie], unplaced: []).notes(leftOut: []).isEmpty)
        #expect(atlas(pins: [savoie]).notes(leftOut: []).isEmpty)
    }

    @Test func theRegionsWithNoPlaceAreNamedWhetherOrNotOthersHaveOne() {
        let names = ["Alpage", "Valley"]
        let note = LocalizedStringResource.mapUnplaced("Alpage; Valley")
        for regions in [[], [savoie]] {
            #expect(RegionMap(regions: regions, unplaced: names).notes(leftOut: []) == [note])
        }
        #expect(atlas(pins: [savoie], unplaced: names).notes(leftOut: []) == [note])
        #expect(atlas(pins: [], unplaced: names).notes(leftOut: []) == [.atlasEmpty, note])
    }

    @Test func theRegionsTooFarAwayAreNamed() {
        let note = LocalizedStringResource.mapTooFar("Brie, France")
        #expect(RegionMap(regions: [savoie, brie], unplaced: []).notes(leftOut: [brie]) == [note])
        #expect(atlas(pins: [savoie, brie]).notes(leftOut: [brie]).first == note)
    }

    /// The names hold commas of their own, so a semicolon stands between them, in the notes
    /// and in what VoiceOver reads for the map.
    @Test func namesInAListAreSetApartBySemicolons() {
        let names = ["Brie, France", "Humboldt County, California", "Savoie, France"]
        #expect(names.inOneLine == "Brie, France; Humboldt County, California; Savoie, France")
        #expect(["Brie, France"].inOneLine == "Brie, France")
        #expect([String]().inOneLine.isEmpty)
        let note = RegionMap(regions: [savoie, brie], unplaced: []).notes(leftOut: [savoie, brie])
        #expect(
            note.map { String(localized: $0) }
                == ["Too far from the others to show with them: Savoie, France; Brie, France"]
        )
    }

    /// The pins of the Atlas count regions and the list beside it counts cheeses. One
    /// region has one pin, which shows no number.
    @Test func theAtlasSaysWhatTheNumbersOnItsPinsCount() {
        #expect(atlas(pins: [savoie, brie]).notes(leftOut: []) == [.atlasPinNumbers])
        #expect(atlas(pins: [savoie]).notes(leftOut: []).isEmpty)
        #expect(String(localized: .atlasCheeses(1)) == "1 cheese")
        #expect(String(localized: .atlasCheeses(23)) == "23 cheeses")
    }

    @Test func aCheeseWithNoRegionSaysSo() {
        #expect(RegionMap(regions: [], unplaced: []).notes(leftOut: []) == [.pageMapNone])
    }

    @Test(arguments: [(1, "1 cheese has no region"), (3, "3 cheeses have no region")])
    func theAtlasCountsTheCheesesWithNoRegion(count: Int, words: String) {
        let notes = atlas(pins: [savoie], cheesesWithoutRegion: count).notes(leftOut: [])
        #expect(notes == [.atlasNoRegion(count)])
        #expect(notes.map { String(localized: $0) } == [words])
    }

    @Test func theAtlasPinsEveryRegionItIsGiven() {
        #expect(atlas(pins: [savoie, brie]).regions == [savoie, brie])
    }

    private func atlas(
        pins regions: [MappedRegion],
        unplaced: [String] = [],
        cheesesWithoutRegion: Int = 0
    ) -> AtlasMap {
        AtlasMap(
            pins: regions.map { AtlasPin(region: $0, cheeses: []) },
            unplaced: unplaced,
            cheesesWithoutRegion: cheesesWithoutRegion,
            choose: { _ in }
        )
    }

    // MARK: Why a lookup failed

    @Test func everyErrorOfMapKitHasItsMeaning() {
        #expect(PlaceLookupError(MKError(.placemarkNotFound)) == .notFound)
        #expect(PlaceLookupError(MKError(.loadingThrottled)) == .tooManyRequests)
        #expect(PlaceLookupError(BookError.placeOutOfRange) == .notFound)
        #expect(PlaceLookupError(PlaceLookupError.offline) == .offline)
    }

    /// The words MapKit has for these are "(MKErrorDomain error 2.)".
    @Test(arguments: [MKError.unknown, .serverFailure, .directionsNotFound, .decodingFailed])
    func aFailureOfTheMapServiceIsToldWithoutItsNumber(code: MKError.Code) {
        let error = PlaceLookupError(MKError(code))
        #expect(error == .noAnswer)
        let reason = String(localized: error.reason)
        #expect(reason == "Apple’s map service could not answer. Try again later.")
    }

    @Test(arguments: [
        URLError.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
        .internationalRoamingOff, .timedOut, .cannotFindHost, .cannotConnectToHost,
    ])
    func aLostConnectionIsFoundInsideMapKitsOwnError(code: URLError.Code) {
        let inner = NSError(
            domain: "Middle",
            code: 1,
            userInfo: [NSUnderlyingErrorKey: URLError(code)]
        )
        let outer = NSError(
            domain: MKErrorDomain,
            code: Int(MKError.serverFailure.rawValue),
            userInfo: [NSUnderlyingErrorKey: inner]
        )
        #expect(PlaceLookupError(URLError(code)) == .offline)
        #expect(PlaceLookupError(outer) == .offline)
    }

    @Test func anyOtherFailureIsToldInTheWordsOfTheSystem() {
        let failure = CocoaError(.fileWriteOutOfSpace)
        let error = PlaceLookupError(failure)
        #expect(error == .failed(failure.localizedDescription))
        #expect(String(localized: error.reason).hasSuffix(failure.localizedDescription))
    }
}
