import Foundation
import ImageIO

/// When, where and by whom a photo was taken, and of what, as far as its file says.
struct PhotoDetails {
    let takenOn: Date?
    /// The date and its zone, as the stored file has them.
    let exifDate: [CFString: Any]
    let caption: String?
    let credit: String?
    let latitude: Double?
    let longitude: Double?

    init(of file: ImageFile, timeZone: TimeZone) {
        func text(_ path: String) -> String? {
            let text = CGImageMetadataCopyStringValueWithPath(file.metadata, nil, path as CFString)
            return Self.unlessBlank(text as String?)
        }
        // Only the moment of exposure counts. The other dates a file carries tell when it was
        // scanned or last edited, and a wrong date is worse than none.
        let moment = text("photoshop:DateCreated").flatMap(Moment.init)
        let zone = [text("exif:OffsetTimeOriginal"), moment?.offset]
            .compactMap { $0.flatMap(Zone.init) }.first
        takenOn = moment?.date(in: zone?.timeZone ?? timeZone)
        var exifDate: [CFString: Any] = [:]
        if takenOn != nil {
            exifDate[kCGImagePropertyExifDateTimeOriginal] = moment?.exifText
            exifDate[kCGImagePropertyExifSubsecTimeOriginal] = moment?.fractionDigits
            exifDate[kCGImagePropertyExifOffsetTimeOriginal] = zone?.exifText
        }
        self.exifDate = exifDate

        caption = text("dc:description")
        let creator = CGImageMetadataCopyTagWithPath(file.metadata, nil, "dc:creator" as CFString)
        let artists = creator.flatMap(CGImageMetadataTagCopyValue) as? [CGImageMetadataTag] ?? []
        credit = Self.unlessBlank(
            artists.compactMap { Self.unlessBlank(CGImageMetadataTagCopyValue($0) as? String) }
                .joined(separator: ", ")
        )

        let place = (
            latitude: text("exif:GPSLatitude").flatMap { Self.degrees($0, "N", "S", limit: 90) },
            longitude: text("exif:GPSLongitude").flatMap { Self.degrees($0, "E", "W", limit: 180) }
        )
        // Void: the receiver had no fix. A camera can also write zeros then, and where the
        // equator crosses the meridian of Greenwich there is only sea.
        let isPlace = place.latitude != nil && place.longitude != nil && place != (0, 0)
            && text("exif:GPSStatus")?.uppercased().hasPrefix("V") != true
        latitude = isPlace ? place.latitude : nil
        longitude = isPlace ? place.longitude : nil
    }

    /// Some cameras fill the fields they do not use with spaces.
    private static func unlessBlank(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == true ? nil : trimmed
    }

    /// An angle as XMP writes it, `46,30.25N` or `46,30,15N`. `nil` when it is off the globe or
    /// without its side, which leaves no telling which of two places is meant. The limit itself
    /// is off the globe too: ImageIO makes 180 of any longitude beyond it.
    ///
    /// ImageIO makes 0 of a fraction over zero, 6/0 for one, and its text does not show which
    /// zeros were real. So the place is accepted, with 0 for that part. The standard has no such
    /// number, and a camera without a fix that writes 0/0 throughout ends up at 0,0.
    private static func degrees(
        _ text: String, _ positive: String, _ negative: String, limit: Double
    ) -> Double? {
        let pattern = /([0-9]+),([0-9.]+)(?:,([0-9.]+))?([A-Za-z])/
        guard let parts = text.wholeMatch(of: pattern)?.output, let degrees = Double(parts.1),
            let minutes = Double(parts.2), let seconds = Double(parts.3 ?? "0")
        else { return nil }
        let size = degrees + minutes / 60 + seconds / 3600
        let side = parts.4.uppercased()
        guard size < limit, side == positive || side == negative else { return nil }
        return side == positive ? size : -size
    }

    /// A date as XMP writes it: `2023-06-14T10:22:03.678+02:00`, with the end left out by a
    /// camera that does not know it.
    private struct Moment {
        let components: DateComponents
        let exifText: String
        let fractionDigits: String?
        let offset: String

        init?(_ text: String) {
            let pattern = #/
                ([0-9]{4})-([0-9]{2})-([0-9]{2})
                (?: T([0-9]{2}):([0-9]{2}) (?: :([0-9]{2}) (?: \.([0-9]+) )? )? )?
                (.*)
                /#
            guard let parts = text.wholeMatch(of: pattern)?.output else { return nil }
            let (hour, minute, second) = (parts.4 ?? "00", parts.5 ?? "00", parts.6 ?? "00")
            components = DateComponents(
                year: Int(parts.1), month: Int(parts.2), day: Int(parts.3),
                hour: Int(hour), minute: Int(minute), second: Int(second)
            )
            exifText = "\(parts.1):\(parts.2):\(parts.3) \(hour):\(minute):\(second)"
            fractionDigits = parts.7.map(String.init)
            // XMP has a letter for it. Exif does not, and ImageIO drops one written there.
            offset = parts.8 == "Z" ? "+00:00" : String(parts.8)
        }

        func date(in timeZone: TimeZone) -> Date? {
            var calendar = Calendar(identifier: .gregorian)
            // A camera whose clock was never set writes zeros. Checked in a zone without
            // daylight saving time, where no hour of the day is ever missing.
            calendar.timeZone = .gmt
            guard components.isValidDate(in: calendar) else { return nil }
            calendar.timeZone = timeZone
            let fraction = Double("0.\(fractionDigits ?? "0")") ?? 0
            return calendar.date(from: components)?.addingTimeInterval(fraction)
        }
    }

    private struct Zone {
        let timeZone: TimeZone
        let exifText: String

        /// - Parameter offset: such as `+02:00`.
        init?(_ offset: String) {
            guard let parts = offset.prefixMatch(of: /[+-]([0-9]{2}):([0-9]{2})/)?.output,
                let hours = Int(parts.1), let minutes = Int(parts.2),
                let timeZone = TimeZone(
                    secondsFromGMT: (offset.hasPrefix("-") ? -60 : 60) * (hours * 60 + minutes)
                )
            else { return nil }
            self.timeZone = timeZone
            exifText = String(parts.0)
        }
    }
}
