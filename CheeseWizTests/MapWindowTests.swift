import CheeseWizCore
import MapKit
import SwiftUI
import XCTest

@testable import CheeseWiz

/// The map of a page in a window, laid out by SwiftUI and framed by MapKit. These are the
/// only tests that make a map: what is seen here are its size and where its pins are, which
/// need no tiles from Apple's servers.
///
/// XCTest, so that the run loop can be turned between looks at the map, and so that a map
/// that never comes to rest ends the test by its time allowance.
@MainActor
final class MapWindowTests: XCTestCase {
    private static let brie = region("Brie, France", 48.85, 3.1, span: 120_000)
    private static let humboldt = region("Humboldt County, California", 40.75, -123.9, span: 167_000)
    private static let francheComte = region("Franche-Comté, France", 46.75, 6.0, span: 284_000)
    private static let savoie = region("Savoie, France", 45.8, 6.5, span: 167_000)
    private static let mexico = region("Mexico", 23.5, -102.5, span: 3_288_000)

    private static func region(
        _ name: String, _ latitude: Double, _ longitude: Double, span: Double
    ) -> MappedRegion {
        MappedRegion(
            id: UUID(),
            name: name,
            place: try! RegionPlace(latitude: latitude, longitude: longitude, spanMeters: span)
        )
    }

    /// The map that went round without end: the taller it was, the less it showed from
    /// west to east, so it left a region out and said so, which made it lower, so it
    /// showed both and said nothing, which made it taller.
    func testATallMapOfRegionsAnOceanApartComesToRest() throws {
        try openTall(laysOutEachTurn: true)
        try openTall(laysOutEachTurn: false)
    }

    private func openTall(laysOutEachTurn: Bool) throws {
        let size = CGSize(width: 366, height: 572)
        let window = MapWindow(regions: [Self.brie, Self.humboldt], size: size, isStill: false)
        window.laysOutEachTurn = laysOutEachTurn
        defer { window.close() }
        // Both regions on their own pins, whole, and clear of the buttons in the corners.
        let rested = try XCTUnwrap(
            window.look { seen in
                let clear = CGRect(x: 0, y: 48, width: seen.map.width, height: seen.map.height - 48)
                    .insetBy(dx: -1, dy: -1)
                return seen.pins.map(\.name) == ["Brie, France", "Humboldt County, California"]
                    && seen.pins.allSatisfy { pin in
                        clear.contains(CGRect(x: pin.x - 14, y: pin.y - 14, width: 28, height: 28))
                    }
            },
            "the map did not come to rest with both pins in sight: \(String(describing: window.seen))"
        )
        XCTAssertEqual(rested.map.width, 366, accuracy: 0.5)
        // Show in Maps is under it.
        XCTAssertGreaterThanOrEqual(rested.map.height, 100)
        XCTAssertLessThanOrEqual(rested.map.height, 572 - 20)
        // And it stays as it is.
        for _ in 0..<40 {
            window.turn()
            XCTAssertEqual(window.seen, rested)
        }
    }

    /// A wide, low map cannot go far enough out for France and Mexico: whatever its words
    /// measure, it leaves Mexico out. The map decides that after it has first been laid
    /// out, when the words under it have been measured, and has to go where it then wants
    /// to be: Mexico's pin is not in sight, and the pins of the others are, whole.
    func testARegionTheMapLeavesOutIsOutOfSight() throws {
        let size = CGSize(width: 800, height: 180)
        try leaveMexicoOut(of: MapWindow(regions: Self.withMexico, size: size, isStill: true), size)
    }

    /// The same on a page that scrolls, where the map is as high as it asks to be: as high
    /// as holds its words at their longest, since it leaves a region out when it is lowest.
    /// The page is laid out several times before it rests, and the map is told other
    /// regions to hold each time: at many widths, since how often depends on what the
    /// words measure.
    func testARegionTheMapOfAPageLeavesOutIsOutOfSight() throws {
        for width in stride(from: 470.0, through: 760, by: 10) {
            let size = CGSize(width: width, height: 132)
            for laysOutEachTurn in [true, false] {
                let window = MapWindow(regions: Self.withMexico, size: size, isStill: true, isOnPage: true)
                window.laysOutEachTurn = laysOutEachTurn
                try leaveMexicoOut(of: window, size)
            }
        }
    }

    private static let withMexico = [francheComte, savoie, mexico]

    /// - Parameter lowest: The width of the map, and the height the words leave it at the
    ///   least. A map that would be lower is as high as it has to be.
    private func leaveMexicoOut(of window: MapWindow, _ lowest: CGSize) throws {
        defer { window.close() }
        // Whether a name is 10 points high or 16, and whatever is under the map.
        for tallestName in [nil, 10, 13, 16] as [CGFloat?] {
            for longestUnder in [0, 40, 400] as [CGFloat] {
                let whole = CGSize(width: lowest.width, height: lowest.height + longestUnder)
                let arrangement = MapArrangement(
                    of: Self.withMexico, in: whole, tallestName: tallestName, longestUnder: longestUnder
                )
                XCTAssertEqual(arrangement.leftOut, [Self.mexico])
            }
        }
        let rested = try XCTUnwrap(window.look(), "the map did not come to rest")
        let reached = CGRect(x: 0, y: 0, width: rested.map.width, height: rested.map.height)
        for pin in rested.pins {
            let frame = CGRect(x: pin.x - 14, y: pin.y - 14, width: 28, height: 28)
            if pin.name == Self.mexico.name {
                XCTAssertFalse(reached.intersects(frame), "\(rested)")
            } else {
                XCTAssertTrue(reached.contains(frame), "\(rested)")
            }
        }
        XCTAssertGreaterThan(rested.pins.count, 1, "\(rested)")
    }

    /// As a page does when its map is enlarged and made small again, when a phone is
    /// turned, and when a window is dragged wider.
    private static let sizes = [
        CGSize(width: 180, height: 220), CGSize(width: 600, height: 420),
        CGSize(width: 366, height: 200), CGSize(width: 366, height: 560),
        CGSize(width: 740, height: 200), CGSize(width: 221, height: 270),
        CGSize(width: 366, height: 200),
    ]

    /// Two regions that are one pin on a small map, and a third far away.
    func testAMapThatHasChangedItsSizeIsAsANewMapOfThatSize() throws {
        try changeSizes(of: [Self.francheComte, Self.savoie, Self.mexico])
    }

    /// Regions an ocean apart: at most of these sizes the map shows all it can, and is sent
    /// as far out at one size as at the next.
    func testAMapOfRegionsFarApartThatHasChangedItsSizeIsAsANewMap() throws {
        try changeSizes(of: [Self.brie, Self.humboldt])
    }

    /// Both in a window that is laid out step by step and in one left to itself.
    private func changeSizes(of regions: [MappedRegion]) throws {
        for laysOutEachTurn in [true, false] {
            let changed = MapWindow(regions: regions, size: Self.sizes[0], isStill: true)
            changed.laysOutEachTurn = laysOutEachTurn
            defer { changed.close() }
            XCTAssertNotNil(changed.look(), "the first map did not come to rest")
            for size in Self.sizes.dropFirst() {
                let new = MapWindow(regions: regions, size: size, isStill: true)
                let fresh = try XCTUnwrap(new.look(), "a new map of \(size) did not come to rest")
                new.close()
                XCTAssertFalse(fresh.pins.isEmpty)
                changed.resize(to: size)
                let resized = changed.look(until: { $0.isNear(fresh) })
                XCTAssertNotNil(
                    resized,
                    "at \(size), \(laysOutEachTurn): \(String(describing: changed.seen)), new: \(fresh)"
                )
            }
        }
    }
}

/// What a map shows: where it is in its window, and the middle of each of its pins in the
/// map, by name.
struct SeenMap: Equatable, CustomStringConvertible {
    struct Pin: Equatable {
        let name: String
        let x: Double
        let y: Double
    }

    let map: CGRect
    let pins: [Pin]

    func isNear(_ other: SeenMap) -> Bool {
        abs(map.width - other.map.width) < 0.5 && abs(map.height - other.map.height) < 0.5
            && pins.map(\.name) == other.pins.map(\.name)
            && zip(pins, other.pins).allSatisfy { abs($0.x - $1.x) < 1 && abs($0.y - $1.y) < 1 }
    }

    var description: String {
        let pins = pins.map { "\($0.name) (\(Int($0.x)), \(Int($0.y)))" }
        return "map \(Int(map.width)) x \(Int(map.height)): \(pins)"
    }
}

/// A window that shows a `RegionMap` in a frame of a size, or on a page, at its top left
/// corner.
@MainActor
final class MapWindow {
    @Observable final class Frame {
        var size: CGSize
        init(size: CGSize) { self.size = size }
    }

    private struct Content: View {
        let regions: [MappedRegion]
        let isStill: Bool
        let isOnPage: Bool
        let frame: Frame

        var body: some View {
            Group {
                let map = RegionMap(regions: regions, unplaced: [], isStill: isStill)
                if isOnPage {
                    ScrollView {
                        HeightToFit(least: frame.size.height) { map }.frame(width: frame.size.width)
                    }
                } else {
                    map.frame(width: frame.size.width, height: frame.size.height)
                }
            }
            // Away from the bars of the screen: a map that touches them goes on under them.
            .padding(80)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
        }
    }

    private let frame: Frame
    /// A window that is laid out each time it is looked at takes one step at a time. Left
    /// to itself, as the window of an app is, it takes several steps before it is drawn,
    /// and what a view is told between them can be lost.
    var laysOutEachTurn = true
    #if os(macOS)
        private let window: NSWindow
    #else
        private let window: UIWindow
    #endif

    /// - Parameter isOnPage: Whether the map is on a page that scrolls, which gives it the
    ///   width of the size and the height it asks for, the height of the size at the least.
    init(regions: [MappedRegion], size: CGSize, isStill: Bool, isOnPage: Bool = false) {
        frame = Frame(size: size)
        let content = Content(regions: regions, isStill: isStill, isOnPage: isOnPage, frame: frame)
        #if os(macOS)
            window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1000, height: 900),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: content)
            window.orderBack(nil)
        #else
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }[0]
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 1000, height: 900)
            window.rootViewController = UIHostingController(rootView: content)
            window.isHidden = false
        #endif
    }

    func resize(to size: CGSize) { frame.size = size }

    func close() {
        #if os(macOS)
            window.close()
        #else
            window.isHidden = true
        #endif
    }

    /// Lays the window out, and lets what that has started happen.
    func turn() {
        if laysOutEachTurn {
            #if os(macOS)
                window.contentView?.layoutSubtreeIfNeeded()
            #else
                window.layoutIfNeeded()
            #endif
            CATransaction.flush()
        }
        RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
    }

    /// What the map shows now. Nil while there is no map.
    var seen: SeenMap? {
        #if os(macOS)
            let root: PlatformView? = window.contentView
        #else
            let root: PlatformView? = window
        #endif
        guard let root, let map = Self.map(in: root) else { return nil }
        let pins = map.annotations.map { annotation in
            let point = map.convert(annotation.coordinate, toPointTo: map)
            return SeenMap.Pin(name: (annotation.title ?? nil) ?? "", x: point.x, y: point.y)
        }
        return SeenMap(
            map: map.convert(map.bounds, to: nil),
            pins: pins.sorted { $0.name < $1.name }
        )
    }

    /// Turns the run loop until the map meets a condition, and has pins, and has then been
    /// the same for ten turns. Nil when that has not happened after 300 turns.
    func look(until isWanted: (SeenMap) -> Bool = { _ in true }) -> SeenMap? {
        var last: SeenMap?
        var same = 0
        for _ in 0..<300 {
            turn()
            let seen = seen
            same = seen == last ? same + 1 : 0
            last = seen
            if let seen, same >= 10, !seen.pins.isEmpty, isWanted(seen) { return seen }
        }
        return nil
    }

    #if os(macOS)
        private typealias PlatformView = NSView
    #else
        private typealias PlatformView = UIView
    #endif

    private static func map(in view: PlatformView) -> MKMapView? {
        if let map = view as? MKMapView { return map }
        for child in view.subviews {
            if let map = map(in: child) { return map }
        }
        return nil
    }
}
