import Foundation
import Testing

@testable import CheeseWizCore

/// Where the spans of the bundled regions come from. A span is the side of the square,
/// centered on the region's pin, that the map frames. Each is measured here as the
/// smallest such square that holds the region's boundary, rounded up to a kilometer.
struct RegionSpanTests {
    /// The boundary of each region as OpenStreetMap has it, by the corners of its box:
    /// south, north, west, east, in degrees, as Nominatim gave them on 2026-12-29. A
    /// region with several rows is measured as all of them together: historical Savoy
    /// is two departments, Lorraine four, the East Midlands six counties, and the
    /// Allgäu four districts. A country's boundary takes in its waters.
    ///
    /// © OpenStreetMap contributors, available under the Open Database License:
    /// https://www.openstreetmap.org/copyright
    private static let boundaries: [String: [[Double]]] = [
        "region.campania": [
            // Campania, relation 40218
            [39.9905, 41.5081, 13.7624, 15.8064],
        ],
        "region.puglia": [
            // Puglia, relation 40095
            [39.7896, 42.2265, 14.9342, 18.5205],
        ],
        "region.lazio": [
            // Lazio, relation 40784
            [40.7849, 42.8387, 11.4492, 14.0276],
        ],
        "region.lombardy": [
            // Lombardia, relation 44879
            [44.6799, 46.6354, 8.4979, 11.4276],
        ],
        "region.piedmont": [
            // Piemonte, relation 44874
            [44.0597, 46.4643, 6.6273, 9.2142],
        ],
        "region.emilia-romagna": [
            // Emilia-Romagna, relation 42611
            [43.7308, 45.1395, 9.1979, 12.7559],
        ],
        "region.po-valley": [
            // Pianura Padana, relation 11744240
            [44.0385, 45.8498, 7.2886, 12.5640],
        ],
        "region.sardinia": [
            // Sardigna/Sardegna, relation 7361997
            [38.8591, 41.3131, 8.1308, 9.8293],
        ],
        "region.greece": [
            // Ελλάς, relation 192307
            [34.7189, 41.7489, 19.1128, 29.6838],
        ],
        "region.cyprus": [
            // Κύπρος - Kıbrıs, relation 3263732
            [34.5624, 35.6960, 32.2692, 34.5885],
        ],
        "region.mexico": [
            // México, relation 114686
            [14.3812, 32.7187, -118.5992, -86.4933],
        ],
        "region.oaxaca": [
            // Oaxaca, relation 2529822
            [15.6569, 18.6697, -98.5527, -93.8674],
        ],
        "region.humboldt-county": [
            // Humboldt County, relation 396458
            [40.0014, 41.4658, -124.4820, -123.4058],
        ],
        "region.monterey": [
            // Monterey County, relation 396485
            [35.7890, 36.9194, -122.0609, -120.2139],
        ],
        "region.loire-valley": [
            // Val de Loire, relation 17212045
            [46.9929, 47.9076, -1.4811, 2.6316],
        ],
        "region.normandy": [
            // Normandie, relation 3793170
            [48.1794, 50.0722, -1.9551, 1.8029],
        ],
        "region.burgundy": [
            // Bourgogne, relation 27768
            [46.1560, 48.4001, 2.8445, 5.5189],
        ],
        "region.alsace": [
            // Collectivité européenne d'Alsace, relation 12104207
            [47.4203, 49.0778, 6.8413, 8.2326],
        ],
        "region.lorraine": [
            // Meurthe-et-Moselle, relation 51856
            [48.3489, 49.5633, 5.4261, 7.1232],
            // Meuse, relation 7382
            [48.4091, 49.6169, 4.8885, 5.8542],
            // Moselle, relation 51854
            [48.5266, 49.5149, 5.8918, 7.6388],
            // Vosges, relation 7384
            [47.8137, 48.5137, 5.3936, 7.1984],
        ],
        "region.savoie": [
            // Savoie, relation 7425
            [45.0516, 45.9383, 5.6218, 7.1859],
            // Haute-Savoie, relation 7407
            [45.6817, 46.4564, 5.8051, 7.0445],
        ],
        "region.aveyron": [
            // Aveyron, relation 7451
            [43.6907, 44.9412, 1.8397, 3.4520],
        ],
        "region.franche-comte": [
            // Franche-Comté, relation 8642
            [46.2610, 48.0241, 5.2520, 7.1433],
        ],
        "region.lille": [
            // Lille, relation 1643919
            [50.4416, 50.7946, 2.7891, 3.3291],
        ],
        "region.liege": [
            // Liège, relation 1407192
            [50.1295, 50.8121, 4.9793, 6.4081],
        ],
        "region.allgau": [
            // Landkreis Oberallgäu, relation 62415
            [47.2701, 47.8638, 9.9584, 10.5113],
            // Landkreis Unterallgäu, relation 62398
            [47.8201, 48.2296, 10.0770, 10.7081],
            // Landkreis Ostallgäu, relation 62533
            [47.5139, 48.1114, 10.3249, 10.9539],
            // Landkreis Lindau, relation 62672
            [47.5285, 47.6878, 9.6022, 10.0770],
        ],
        "region.east-midlands": [
            // Derbyshire, relation 195384
            [52.6965, 53.5405, -2.0341, -1.1665],
            // Nottinghamshire, relation 181040
            [52.7894, 53.5025, -1.3446, -0.6663],
            // Leicestershire, relation 189890
            [52.3922, 52.9777, -1.5975, -0.6641],
            // Lincolnshire, relation 78312
            [52.6402, 53.6164, -0.8207, 0.3580],
            // Northamptonshire, relation 63375
            [51.9773, 52.6436, -1.3324, -0.3416],
            // Rutland, relation 57398
            [52.5248, 52.7598, -0.8218, -0.4284],
        ],
        "region.somerset": [
            // Somerset, relation 3125930
            [50.8208, 51.5027, -3.8398, -2.2444],
        ],
        "region.asturias": [
            // Asturias / Asturies, relation 349033
            [42.8825, 43.6665, -7.1832, -4.5106],
        ],
        "region.south-holland": [
            // Zuid-Holland, relation 47772
            [51.6438, 52.3325, 3.7737, 5.0314],
        ],
        "region.north-holland": [
            // Noord-Holland, relation 47654
            [52.1659, 53.2143, 4.4776, 5.3773],
        ],
        "region.denmark": [
            // Danmark, relation 50046
            [54.4517, 57.9524, 7.7153, 15.5531],
        ],
        "region.valais": [
            // Valais/Wallis, relation 1686699
            [45.8582, 46.6540, 6.7706, 8.4785],
        ],
        "region.fribourg": [
            // Fribourg/Freiburg, relation 1698314
            [46.4379, 47.0068, 6.7419, 7.3802],
        ],
        "region.emmental": [
            // Verwaltungskreis Emmental, relation 1684808
            [46.7856, 47.1684, 7.5046, 7.9562],
        ],
        "region.gudbrandsdalen": [
            // Gudbrandsdalen, way 458458862
            [61.1055, 62.0544, 9.1162, 10.4483],
        ],
    ]

    /// Regions with no boundary on the map to measure. Their spans are estimates.
    private static let estimated: Set<String> = [
        "region.brie", "region.la-mancha", "region.northern-india",
    ]

    private static let metersInADegreeOfLatitude = 111_190.0
    private static let metersInADegreeOfLongitudeAtTheEquator = 111_320.0

    /// The side of the smallest square around the pin that holds every box.
    private static func neededSpan(around latitude: Double, _ longitude: Double, holding boxes: [[Double]]) -> Double {
        let east = metersInADegreeOfLongitudeAtTheEquator * cos(latitude * .pi / 180)
        let reaches = boxes.flatMap { box in
            [
                (latitude - box[0]) * metersInADegreeOfLatitude,
                (box[1] - latitude) * metersInADegreeOfLatitude,
                (longitude - box[2]) * east,
                (box[3] - longitude) * east,
            ]
        }
        return 2 * (reaches.max() ?? 0)
    }

    @Test func everyBundledRegionsSquareHoldsItsBoundaryAndNoMoreThanAKilometerBeyond() throws {
        let regions = try StarterSetTests.BundledFile().values.filter { $0["kind"] as? String == "region" }
        let keys = try regions.map { try #require($0["key"] as? String) }
        #expect(Set(keys) == Set(Self.boundaries.keys).union(Self.estimated))
        for region in regions {
            let key = try #require(region["key"] as? String)
            guard let boxes = Self.boundaries[key] else { continue }
            let latitude = try #require(region["latitude"] as? Double, "\(key)")
            let longitude = try #require(region["longitude"] as? Double, "\(key)")
            let span = try #require(region["spanMeters"] as? Double, "\(key)")
            let needed = Self.neededSpan(around: latitude, longitude, holding: boxes)
            // The corners are kept to four places, which is some tens of meters.
            #expect((needed - 50...needed + 1000).contains(span), "\(key): \(span) for \(needed)")
        }
    }
}
