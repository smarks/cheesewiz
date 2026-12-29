import Foundation
import ImageIO
import Testing

@testable import CheeseWizCore

/// Read out of real files, since what ImageIO makes of a file's fields is part of it.
extension PhotoTests {
    private func read(
        _ properties: [CFString: Any], timeZone: String = "America/New_York"
    ) async throws -> ImportedPhoto {
        let file = try PhotoFixture(
            image: PhotoFixture.quarters(width: 60, height: 40), properties: properties
        ).data()
        return try await PhotoImporter().read(
            file, timeZone: #require(TimeZone(identifier: timeZone))
        )
    }

    @Test(arguments: [
        ("+02:00", "2023-06-14T08:22:03Z"), ("-03:30", "2023-06-14T13:52:03Z"),
        // No zone, and one the camera did not know: the time in New York.
        (nil, "2023-06-14T14:22:03Z"), ("   :  ", "2023-06-14T14:22:03Z"),
    ])
    func dateTakenIsReadInItsZone(offset: String?, expected: String) async throws {
        var exif: [CFString: Any] = [kCGImagePropertyExifDateTimeOriginal: "2023:06:14 10:22:03"]
        exif[kCGImagePropertyExifOffsetTimeOriginal] = offset
        let photo = try await read([kCGImagePropertyExifDictionary: exif])
        #expect(photo.takenOn == (try Date(expected, strategy: .iso8601)))
    }

    /// Two in the morning did not exist in New York that day, but did where the photo was
    /// taken.
    @Test func hourSkippedByDaylightSavingTimeStillGivesADate() async throws {
        let photo = try await read([
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2023:03:12 02:30:00"
            ]
        ])
        #expect(photo.takenOn == (try Date("2023-03-12T07:30:00Z", strategy: .iso8601)))
    }

    @Test(arguments: ["0000:00:00 00:00:00", "    :  :     :  :  ", "2023:02:30 10:00:00", "soon"])
    func impossibleDateIsNoDate(text: String) async throws {
        let photo = try await read([
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: text]
        ])
        #expect(photo.takenOn == nil)
        let stored = try OpenedPhoto(photo.original)
            .property(kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal)
        #expect(stored == nil)
    }

    @Test func dateOfScanningOrEditingIsNotTheDateTaken() async throws {
        let photo = try await read([
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeDigitized: "2023:06:14 10:22:03"
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFDateTime: "2023:06:14 10:22:03"
            ],
        ])
        #expect(photo.takenOn == nil)
    }

    private func position(
        _ latitude: Double?, _ northOrSouth: String?, _ longitude: Double?, _ eastOrWest: String?
    ) -> [CFString: Any] {
        var fields: [CFString: Any] = [:]
        fields[kCGImagePropertyGPSLatitude] = latitude
        fields[kCGImagePropertyGPSLatitudeRef] = northOrSouth
        fields[kCGImagePropertyGPSLongitude] = longitude
        fields[kCGImagePropertyGPSLongitudeRef] = eastOrWest
        return [kCGImagePropertyGPSDictionary: fields]
    }

    @Test(arguments: [
        ("N", "E", 46.5, 6.25), ("N", "W", 46.5, -6.25),
        ("S", "E", -46.5, 6.25), ("S", "W", -46.5, -6.25),
    ])
    func southAndWestAreNegative(
        northOrSouth: String, eastOrWest: String, latitude: Double, longitude: Double
    ) async throws {
        let photo = try await read(position(46.5, northOrSouth, 6.25, eastOrWest))
        #expect(photo.latitude == latitude)
        #expect(photo.longitude == longitude)
    }

    @Test func equatorIsAPlaceAndNoFixIsNot() async throws {
        let onTheEquator = try await read(position(0, "N", 6.25, "E"))
        #expect(onTheEquator.latitude == 0)
        #expect(onTheEquator.longitude == 6.25)
        #expect(try await read(position(0, "N", 0, "E")).latitude == nil)
    }

    @Test func halfAPositionIsNone() async throws {
        let photo = try await read(position(46.5, "N", nil, nil))
        #expect(photo.latitude == nil)
        #expect(photo.longitude == nil)
    }

    @Test func fileThatSaysNothingGivesNothing() async throws {
        let photo = try await read([:])
        #expect(photo.takenOn == nil)
        #expect(photo.caption == nil)
        #expect(photo.credit == nil)
        #expect(photo.latitude == nil)
        #expect(photo.longitude == nil)
    }

    // MARK: Fields as cameras write them, and ImageIO does not

    /// Out of a JPEG with only these fields, in New York.
    private func read(_ segments: Data...) async throws -> ImportedPhoto {
        let picture = try PhotoFixture(image: PhotoFixture.quarters(width: 60, height: 40)).data()
        let file = RawJPEG.file(picture, with: segments.reduce(Data(), +))
        return try await PhotoImporter().read(
            file, timeZone: #require(TimeZone(identifier: "America/New_York"))
        )
    }

    private func date(_ text: String) throws -> Date {
        try Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    private typealias Clock = (fields: [Int: String], expected: String, storedZone: String?)

    private static let clocks: [Clock] = [
        // The first is the zone of the last change to the file, wherever that was made.
        ([0x9010: "+05:00"], "2023-06-14T14:22:03.000Z", nil),
        ([0x9010: "+05:00", 0x9011: "+02:00"], "2023-06-14T08:22:03.000Z", "+02:00"),
        ([0x9010: "+05:00", 0x9011: "+99:00"], "2023-06-14T14:22:03.000Z", nil),
        // Not a zone by the standard of Exif.
        ([0x9011: "Z"], "2023-06-14T14:22:03.000Z", nil),
        ([0x9011: "+00:00"], "2023-06-14T10:22:03.000Z", "+00:00"),
        ([0x9291: "678"], "2023-06-14T14:22:03.678Z", nil),
        ([0x9291: "05", 0x9011: "+02:00"], "2023-06-14T08:22:03.050Z", "+02:00"),
    ]

    /// Each in both orders of bytes.
    @Test(arguments: clocks, RawFields.Order.allCases)
    private func zoneAndFractionOfASecondAreRead(
        photo: Clock, order: RawFields.Order
    ) async throws {
        let exif = photo.fields.reduce(RawFields(order).text(0x9003, "2023:06:14 10:22:03")) {
            $0.text($1.key, $1.value)
        }
        let read = try await read(RawFields.photo(RawFields(order), exif: exif).segment)
        let takenOn = try #require(read.takenOn)
        #expect(abs(takenOn.timeIntervalSince(try date(photo.expected))) < 0.0005)
        let stored = try OpenedPhoto(read.original)
        let zone = stored.property(
            kCGImagePropertyExifDictionary, kCGImagePropertyExifOffsetTimeOriginal
        )
        #expect(zone as? String == photo.storedZone)
    }

    @Test(arguments: [
        ("2023-06-14T10:22:03+02:00", "2023-06-14T08:22:03.000Z"),
        ("2023-06-14T10:22:03.25Z", "2023-06-14T10:22:03.250Z"),
        ("2023-06-14T10:22", "2023-06-14T14:22:00.000Z"),
        // A day without a time counts from its midnight.
        ("2023-06-14", "2023-06-14T04:00:00.000Z"),
    ])
    func dateOfAPhotoDescribedOnlyInXMPIsRead(text: String, expected: String) async throws {
        let packet = RawJPEG.packet(
            namespaces: ["photoshop": "http://ns.adobe.com/photoshop/1.0/"],
            "<photoshop:DateCreated>\(text)</photoshop:DateCreated>"
        )
        #expect(try await read(RawJPEG.segment(packet: packet)).takenOn == date(expected))
    }

    /// A year alone, which ImageIO makes the first of January of.
    @Test(arguments: ["1987", "1987-05"])
    func dateWithoutADayIsNone(text: String) async throws {
        let packet = RawJPEG.packet(
            namespaces: ["photoshop": "http://ns.adobe.com/photoshop/1.0/"],
            "<photoshop:DateCreated>\(text)</photoshop:DateCreated>"
        )
        #expect(try await read(RawJPEG.segment(packet: packet)).takenOn == nil)
    }

    /// What is stored says the same as what was read, but for the place and the caption.
    @Test func storedFileTellsTheSameDateAndMaker() async throws {
        let exif = RawFields().text(0x9003, "2023:06:14 10:22:03").text(0x9011, "+00:00")
            .text(0x9291, "678")
        let main = RawFields().text(270, "A wheel of Comté").text(315, "Some Artist")
        let photo = try await read(RawFields.photo(main, exif: exif, position: .position()).segment)
        #expect(photo.latitude == -33.5)
        let again = try await PhotoImporter().read(photo.original)
        #expect(again.takenOn == photo.takenOn)
        #expect(again.credit == "Some Artist")
        #expect(again.caption == nil)
        #expect(again.latitude == nil)
    }

    // MARK: Caption and credit

    @Test func captionAndCreditAreReadHoweverTheyAreWritten() async throws {
        let exif = RawFields().text(270, " A wheel of Comté\n").text(315, "Some Artist")
        let inExif = try await read(RawFields.photo(exif).segment)
        #expect(inExif.caption == "A wheel of Comté")
        #expect(inExif.credit == "Some Artist")

        let packet = RawJPEG.packet(
            namespaces: ["dc": "http://purl.org/dc/elements/1.1/"],
            """
            <dc:description><rdf:Alt><rdf:li xml:lang="x-default">A wheel of Comté</rdf:li>\
            </rdf:Alt></dc:description>\
            <dc:creator><rdf:Seq><rdf:li>Ann</rdf:li><rdf:li> </rdf:li><rdf:li>Bob</rdf:li>\
            </rdf:Seq></dc:creator>
            """
        )
        let inXMP = try await read(RawJPEG.segment(packet: packet))
        #expect(inXMP.caption == "A wheel of Comté")
        #expect(inXMP.credit == "Ann, Bob")
    }

    /// Some cameras fill what they do not use with spaces.
    @Test func blankFieldsSayNothing() async throws {
        let blank = String(repeating: " ", count: 31)
        let main = RawFields().text(270, blank).text(271, blank).text(315, blank)
            .text(33432, blank)
        let exif = RawFields().text(0x9003, "2023:06:14 10:22:03").text(0x9011, "      ")
        let photo = try await read(RawFields.photo(main, exif: exif, position: .position()).segment)
        #expect(photo.caption == nil)
        #expect(photo.credit == nil)
        #expect(photo.takenOn == (try date("2023-06-14T14:22:03.000Z")))
        #expect(photo.latitude == -33.5)
    }

    // MARK: Place

    /// ImageIO takes a missing side for north or east.
    @Test func positionThatDoesNotSayWhereIsNone() async throws {
        let (latitude, longitude): (RawFields.Fractions, RawFields.Fractions) = (
            [(46, 1), (30, 1), (0, 1)], [(6, 1), (15, 1), (0, 1)]
        )
        let positions: [RawFields] = [
            .position([(0, 0), (0, 0), (0, 0)], "N", [(0, 0), (0, 0), (0, 0)], "E"),
            .position(latitude, "N", longitude, "E", status: "V"),
            .position(latitude, nil, longitude, "E"), .position(latitude, "N", longitude, nil),
            .position(latitude, "?", longitude, "E"), .position(latitude, "E", longitude, "N"),
            .position([(91, 1), (0, 1), (0, 1)], "N", longitude, "E"),
            .position(latitude, "N", [(181, 1), (0, 1), (0, 1)], "E"),
            .position(latitude, "N", [(359, 1), (0, 1), (0, 1)], "E"),
        ]
        for (number, position) in positions.enumerated() {
            let photo = try await read(RawFields.photo(position: position).segment)
            #expect(photo.latitude == nil, "\(number)")
            #expect(photo.longitude == nil, "\(number)")
        }
    }

    @Test func positionIsReadInTheFormsThatCamerasWrite() async throws {
        for (south, west) in [("S", "W"), ("s", "w")] {
            let position = RawFields.position(
                [(33, 1), (3000, 100), (0, 1)], south, [(70, 1), (0, 1), (900, 1)], west,
                status: "A"
            )
            let photo = try await read(RawFields.photo(position: position).segment)
            #expect(photo.latitude == -33.5)
            #expect(photo.longitude == -70.25)
        }
        // A fraction over zero counts as zero.
        let position = RawFields.position([(33, 1), (30, 0), (0, 1)])
        #expect(try await read(RawFields.photo(position: position).segment).latitude == -33)
    }

    /// Two millionths of a degree are a quarter of a meter.
    @Test func positionIsExactToLessThanAMeter() async throws {
        let position = RawFields.position(
            [(46, 1), (31, 1), (12_348, 1000)], "N", [(6, 1), (37, 1), (58_765, 1000)], "E"
        )
        let photo = try await read(RawFields.photo(position: position).segment)
        let latitude = 46 + 31.0 / 60 + 12.348 / 3600
        let longitude = 6 + 37.0 / 60 + 58.765 / 3600
        #expect(try abs(#require(photo.latitude) - latitude) < 0.000_002)
        #expect(try abs(#require(photo.longitude) - longitude) < 0.000_002)
    }

    @Test func positionDescribedOnlyInXMPIsRead() async throws {
        func photo(_ latitude: String, status: String) async throws -> ImportedPhoto {
            let packet = RawJPEG.packet(
                namespaces: ["exif": "http://ns.adobe.com/exif/1.0/"],
                """
                <exif:GPSLatitude>\(latitude)</exif:GPSLatitude>\
                <exif:GPSLongitude>70,15W</exif:GPSLongitude>\
                <exif:GPSStatus>\(status)</exif:GPSStatus>
                """
            )
            return try await read(RawJPEG.segment(packet: packet))
        }
        for latitude in ["33,30S", "33,30.0000S", "33,29,60S"] {
            #expect(try await photo(latitude, status: "A").latitude == -33.5)
            #expect(try await photo(latitude, status: "A").longitude == -70.25)
        }
        #expect(try await photo("33,30S", status: "V").latitude == nil)
        #expect(try await photo("33,30", status: "A").longitude == nil)
    }
}
