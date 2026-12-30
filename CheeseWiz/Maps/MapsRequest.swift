import CheeseWizCore
import MapKit

/// What Show in Maps asks of Apple's Maps app: a pin for each region, and the frame that
/// shows them all.
struct MapsRequest {
    let items: [MKMapItem]
    let options: [String: Any]

    /// Nil when there is no region to show.
    init?(showing regions: [MappedRegion]) {
        guard !regions.isEmpty else { return nil }
        items = regions.map { region in
            let item = MKMapItem(placemark: MKPlacemark(coordinate: region.coordinate))
            item.name = region.name
            return item
        }
        let frame = MapFrame(holding: regions)
        options = [
            MKLaunchOptionsMapCenterKey: NSValue(mkCoordinate: frame.center),
            MKLaunchOptionsMapSpanKey: NSValue(
                mkCoordinateSpan: MKCoordinateSpan(
                    latitudeDelta: frame.latitudeDelta,
                    longitudeDelta: frame.longitudeDelta
                )
            ),
        ]
    }

    /// False when Maps did not open.
    func open() -> Bool {
        MKMapItem.openMaps(with: items, launchOptions: options)
    }
}
