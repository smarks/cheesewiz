import CheeseWizCore
import Foundation
import MapKit

@testable import CheeseWiz

extension MappedRegion {
    /// A region of a test's own, which is in no book.
    static func made(
        _ name: String,
        _ latitude: Double,
        _ longitude: Double,
        span: Double = 150_000
    ) -> MappedRegion {
        MappedRegion(
            id: UUID(),
            name: name,
            place: try! RegionPlace(latitude: latitude, longitude: longitude, spanMeters: span)
        )
    }
}

extension Atlas {
    /// What the Atlas shows of a book that has the starter cheeses and nothing else.
    @MainActor static func ofTheStarters() throws -> Atlas {
        let book = Book(container: try BookContainer.make(at: .inMemory, sync: .off))
        try book.seed(StarterContent(set: .bundled(), photos: .none))
        let contents = try book.snapshot()
        let kinds = try AttributeKinds.bundled().all.filter(\.geocodes)
        return Atlas(try kinds.flatMap { try contents.contents(groupedBy: .kind($0)) })
    }
}

extension MKMapRect {
    /// Where a pin stands in a view this wide that shows this part of the flat map.
    func frameOfPin(at coordinate: CLLocationCoordinate2D, inViewOfWidth width: CGFloat) -> CGRect {
        let middle = place(of: coordinate, inViewOfWidth: width)
        let half = FittedRegions.pinSize / 2
        return CGRect(x: middle.x - half, y: middle.y - half, width: 2 * half, height: 2 * half)
    }
}

extension FittedRegions {
    /// Where the pin of a region stands on the map.
    func frameOfPin(of region: MappedRegion) -> CGRect {
        rect.frameOfPin(at: region.coordinate, inViewOfWidth: size.width)
    }
}
