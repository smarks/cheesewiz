import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// An image file made in code, with whatever metadata a test needs.
struct PhotoFixture {
    var image: CGImage
    var type = UTType.jpeg
    var properties: [CFString: Any] = [:]
    var gainMap: GainMap?
    /// How bright the iPhone's own kind of map says that the photo gets. Older ones leave that to
    /// the maker's notes.
    var headroom: Double?

    /// The two ways an HDR photo says how to brighten it: the iPhone's own, and the standard
    /// that iOS 18 writes.
    enum GainMap: CaseIterable {
        case apple, iso

        /// The iOS simulator does not write the second.
        static var writable: [GainMap] {
            #if targetEnvironment(simulator)
                [.apple]
            #else
                allCases
            #endif
        }

        var kind: CFString {
            switch self {
            case .apple: kCGImageAuxiliaryDataTypeHDRGainMap
            case .iso: kCGImageAuxiliaryDataTypeISOGainMap
            }
        }
    }

    func data() throws -> Data {
        let output = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        if let gainMap {
            let map = try Self.info(
                for: gainMap, width: image.width / 2, height: image.height / 2, headroom: headroom
            )
            CGImageDestinationAddAuxiliaryDataInfo(
                destination, gainMap.kind, map as CFDictionary
            )
        }
        try #require(CGImageDestinationFinalize(destination))
        return output as Data
    }

    // MARK: Metadata

    static var place: [CFString: Any] {
        [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 33.5, kCGImagePropertyGPSLatitudeRef: "S",
                kCGImagePropertyGPSLongitude: 70.25, kCGImagePropertyGPSLongitudeRef: "W",
                kCGImagePropertyGPSDateStamp: placeDateStamp,
            ] as [CFString: Any],
            kCGImagePropertyIPTCDictionary: [
                kCGImagePropertyIPTCCity: placeName,
                kCGImagePropertyIPTCSubLocation: placeName,
                kCGImagePropertyIPTCProvinceState: placeName,
                kCGImagePropertyIPTCCountryPrimaryLocationName: placeName,
            ],
        ]
    }
    /// Both can be searched for in a file's bytes.
    static let placeName = "Valparaiso"
    static let placeDateStamp = "2019:11:05"

    static var camera: [CFString: Any] {
        [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2023:06:14 10:22:03",
                kCGImagePropertyExifOffsetTimeOriginal: "+02:00",
            ],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "Test Camera"],
            // The two notes an iPhone gain map is scaled by.
            kCGImagePropertyMakerAppleDictionary: ["33": 1.5, "48": 0.7],
        ]
    }

    static func info(
        for gainMap: GainMap, width: Int, height: Int, headroom: Double? = nil
    ) throws -> [CFString: Any] {
        // ImageIO takes an ISO gain map only with the prefixes it uses itself.
        let namespace = gainMap == .apple ? "HDRGainMap" : "HDRToneMap"
        func elements(_ values: KeyValuePairs<String, String>) -> String {
            values.map { "<\(namespace):\($0)>\($1)</\(namespace):\($0)>" }.joined()
        }
        let channel = elements([
            "GainMapMin": "0", "GainMapMax": "1.5", "Gamma": "1", "BaseOffset": "0.00001",
            "AlternateOffset": "0.00001",
        ])
        let body =
            switch gainMap {
            case .apple:
                headroom.map {
                    elements(["HDRGainMapVersion": "131072", "HDRGainMapHeadroom": "\($0)"])
                } ?? elements(["HDRGainMapVersion": "65536"])
            case .iso:
                elements([
                    "Version": "1", "BaseHeadroom": "0", "AlternateHeadroom": "1.5",
                    "ChannelMetadata": """
                        <rdf:Seq><rdf:li rdf:parseType="Resource">\(channel)</rdf:li></rdf:Seq>
                        """,
                    "BaseColorIsWorkingColor": "True",
                ])
            }
        let packet = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/">
            <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description rdf:about=""
            xmlns:\(namespace)="http://ns.apple.com/\(namespace)/1.0/">
            \(body)</rdf:Description></rdf:RDF></x:xmpmeta>
            """
        let metadata = try #require(CGImageMetadataCreateFromXMPData(Data(packet.utf8) as CFData))
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        return [
            kCGImageAuxiliaryDataInfoData: Data(repeating: 90, count: width * height),
            kCGImageAuxiliaryDataInfoDataDescription: [
                "PixelFormat": kCVPixelFormatType_OneComponent8,
                "Width": width, "Height": height, "BytesPerRow": width,
            ],
            kCGImageAuxiliaryDataInfoMetadata: metadata,
            kCGImageAuxiliaryDataInfoColorSpace: space,
        ]
    }

    // MARK: Pictures

    typealias Ink = (red: CGFloat, green: CGFloat, blue: CGFloat)

    /// Red, green, blue and yellow, clockwise from the upper left except that blue is lower
    /// left and yellow lower right, so that no two ways of turning it look alike.
    static func quarters(
        width: Int, height: Int, space: CFString = CGColorSpace.sRGB, bitsPerComponent: Int = 8
    ) throws -> CGImage {
        try drawn(width, height, space, bitsPerComponent, .noneSkipLast) { context in
            let (half, rest) = (CGFloat(width) / 2, CGFloat(height) / 2)
            let inks: [(Ink, CGFloat, CGFloat)] = [
                ((1, 0, 0), 0, rest), ((0, 1, 0), half, rest),
                ((0, 0, 1), 0, 0), ((1, 1, 0), half, 0),
            ]
            for (ink, left, bottom) in inks {
                context.setFillColor([ink.red, ink.green, ink.blue, 1])
                context.fill(CGRect(x: left, y: bottom, width: half, height: rest))
            }
        }
    }

    static func flat(
        _ ink: Ink, width: Int = 300, height: Int = 200, space: CFString = CGColorSpace.sRGB,
        bitsPerComponent: Int = 8
    ) throws -> CGImage {
        try drawn(width, height, space, bitsPerComponent, .noneSkipLast) { context in
            context.setFillColor([ink.red, ink.green, ink.blue, 1])
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    /// Lettering on nothing: the left half inked, the right half see-through.
    static func lettering(level: CGFloat) throws -> CGImage {
        try drawn(300, 200, CGColorSpace.sRGB, 8, .premultipliedLast) { context in
            context.setFillColor([level, level, level, 1])
            context.fill(CGRect(x: 0, y: 0, width: 150, height: 200))
        }
    }

    /// The same numbers in every run.
    private struct Chance {
        private var state: UInt64 = 1

        mutating func byte() -> UInt8 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return UInt8(truncatingIfNeeded: state >> 56)
        }

        /// From 0 to 1.
        mutating func share() -> CGFloat { CGFloat(byte()) / 255 }
    }

    /// As little as anything can be compressed.
    static func noise(width: Int, height: Int) throws -> CGImage {
        try drawn(width, height, CGColorSpace.sRGB, 8, .noneSkipLast) { context in
            var chance = Chance()
            let pixels = context.data?.assumingMemoryBound(to: UInt8.self)
            for index in 0..<(context.bytesPerRow * height) { pixels?[index] = chance.byte() }
        }
    }

    /// Large and small shapes whose colors change gradually, more like a photo than noise is.
    static func scene(width: Int, height: Int) throws -> CGImage {
        try drawn(width, height, CGColorSpace.sRGB, 8, .noneSkipLast) { context in
            var chance = Chance()
            let space = try #require(context.colorSpace)
            func gradient() throws -> CGGradient {
                let colors = (0..<8).map { $0 % 4 == 3 ? 1 : chance.share() }
                return try #require(
                    CGGradient(
                        colorSpace: space, colorComponents: colors, locations: [0, 1], count: 2
                    )
                )
            }
            try context.drawLinearGradient(
                gradient(), start: .zero, end: CGPoint(x: 0, y: height), options: []
            )
            for _ in 0..<40 {
                let center = CGPoint(
                    x: chance.share() * CGFloat(width), y: chance.share() * CGFloat(height)
                )
                try context.drawRadialGradient(
                    gradient(), startCenter: center, startRadius: 0, endCenter: center,
                    endRadius: chance.share() * CGFloat(height) / 3, options: []
                )
            }
        }
    }

    /// With a single channel, or the four of a printer at 16 bits each.
    static func redrawn(
        _ image: CGImage, space: CFString, bitsPerComponent: Int
    ) throws -> CGImage {
        let space = try #require(CGColorSpace(name: space))
        let context = try #require(
            CGContext(
                data: nil, width: image.width, height: image.height,
                bitsPerComponent: bitsPerComponent, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
        )
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return try #require(context.makeImage())
    }

    private static func drawn(
        _ width: Int, _ height: Int, _ space: CFString, _ bitsPerComponent: Int,
        _ alpha: CGImageAlphaInfo, _ draw: (CGContext) throws -> Void
    ) throws -> CGImage {
        let space = try #require(CGColorSpace(name: space))
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: bitsPerComponent,
                bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue
            )
        )
        // Without this a color's numbers are taken as sRGB, whatever space is drawn in.
        context.setFillColorSpace(space)
        try draw(context)
        return try #require(context.makeImage())
    }

    // MARK: Files ImageIO cannot write

    /// A WebP of one color, whose pixels take no bits at all.
    static func webP(width: Int, height: Int) -> Data {
        var bits: [Int] = []
        func append(_ value: Int, bitCount: Int) {
            bits += (0..<bitCount).map { value >> $0 & 1 }
        }
        append(0x2F, bitCount: 8)
        append(width - 1, bitCount: 14)
        append(height - 1, bitCount: 14)
        append(0, bitCount: 7)
        // Green, red, blue and alpha: each a code of one symbol, eight bits long.
        for channel in [90, 200, 40, 255] { append(0b101 | channel << 3, bitCount: 11) }
        append(0b0001, bitCount: 4)
        while bits.count % 16 != 0 { bits.append(0) }
        let payload = stride(from: 0, to: bits.count, by: 8).map { start in
            UInt8(bits[start..<(start + 8)].reversed().reduce(0) { $0 << 1 | $1 })
        }
        let little = RawFields(.little)
        return Data("RIFF".utf8) + little.integer(4 + 8 + payload.count, 4)
            + Data("WEBPVP8L".utf8) + little.integer(payload.count, 4) + Data(payload)
    }

    /// How the picture data of a TIFF is divided, and the size of the numbers that say where.
    enum TIFFLayout: CaseIterable { case strips, stripsInShorts, tiles }

    /// A gray TIFF whose directory comes before its picture, as a camera writes it. ImageIO
    /// writes the directory last. The flags say what the picture is to others in the file, which
    /// can be listed in directories at the positions given.
    static func tiff(
        width: Int = 160, height: Int = 128, layout: TIFFLayout = .strips,
        order: RawFields.Order = .little, flags: Int = 0, others: [Int] = []
    ) -> Data {
        let (partHeight, partCount) = (height / 2, 2)
        let partLength = width * partHeight * 3
        return RawFields.file(
            followedBy: Data(repeating: 120, count: partLength * partCount)
        ) { start in
            let starts = (0..<partCount).map { start + $0 * partLength }
            let lengths = starts.map { _ in partLength }
            var fields = RawFields(order).long(254, flags).long(256, width).long(257, height)
                .short(258, 8, 8, 8).short(259, 1).short(262, 2).short(277, 3)
            if !others.isEmpty { fields = fields.longs(330, others) }
            return switch layout {
            case .strips: fields.longs(273, starts).long(278, partHeight).longs(279, lengths)
            case .stripsInShorts:
                fields.shorts(273, starts).long(278, partHeight).shorts(279, lengths)
            case .tiles:
                fields.long(322, width).long(323, partHeight).longs(324, starts)
                    .longs(325, lengths)
            }
        }
    }

    /// The same TIFF with its picture listed once more, in a directory that follows the first.
    static func listedTwice(tiff: Data) -> Data {
        let end = 10 + Int(tiff[8]) * 12
        return tiff.prefix(end) + RawFields().integer(tiff.count, 4) + tiff.dropFirst(end + 4)
            + tiff[8..<end] + Data(count: 4)
    }

    /// Black and white with nothing outside its directory but the picture: a single strip.
    private static func singleStrip(at start: Int, width: Int, height: Int) -> RawFields {
        RawFields().long(256, width).long(257, height).short(258, 8).short(259, 1).short(262, 1)
            .long(273, start).short(277, 1).long(278, height).long(279, width * height)
            .short(296, 2)
    }

    static func tiffEndingInItsDirectory(width: Int = 160, height: Int = 128) -> Data {
        let fields = singleStrip(at: 8, width: width, height: height)
        let pixels = Data(repeating: 120, count: width * height)
        return fields.data.prefix(4) + fields.integer(8 + pixels.count, 4) + pixels
            + fields.data.dropFirst(8)
    }

    /// The kind of TIFF that has room for more than four gigabytes: with 43 for 42, and with
    /// lengths and positions of eight bytes.
    static func bigTIFF(width: Int = 160, height: Int = 128) -> Data {
        let little = RawFields()
        let count = singleStrip(at: 0, width: width, height: height).fields.count
        let start = 16 + 8 + count * 20 + 8
        let entries = singleStrip(at: start, width: width, height: height).fields.map { field in
            little.integer(field.tag, 2) + little.integer(field.type, 2)
                + little.integer(field.count, 8) + field.value
                + Data(count: 8 - field.value.count)
        }
        return Data("II".utf8) + little.integer(43, 2) + little.integer(8, 2)
            + little.integer(0, 2) + little.integer(16, 8) + little.integer(count, 8)
            + Data(entries.joined()) + Data(count: 8)
            + Data(repeating: 120, count: width * height)
    }

    /// A TIFF of one color out of a palette, which comes after the picture.
    static func tiffWithPalette(width: Int = 160, height: Int = 128) -> Data {
        let pixels = Data(repeating: 7, count: width * height)
        // As many reds as a pixel has values, then the greens, then the blues.
        let palette = [200, 60, 30].map { Data(repeating: $0, count: 256 * 2) }.reduce(Data(), +)
        return RawFields.file(followedBy: pixels + palette) { start in
            RawFields().long(256, width).long(257, height).short(258, 8).short(259, 1)
                .short(262, 3).long(273, start).short(277, 1).long(278, height)
                .long(279, pixels.count).shorts(320, count: 3 * 256, at: start + pixels.count)
        }
    }

    /// The gray RAW file of a camera. ImageIO takes a much smaller one for a TIFF.
    static func raw(width: Int = 300, height: Int = 200) -> Data {
        let pixels = Data(repeating: 120, count: width * height * 3)
        let identity = (0..<9).map { ($0 % 4 == 0 ? 1 : 0, 1) }
        return RawFields.file(followedBy: pixels) { start in
            RawFields().long(254, 0).long(256, width).long(257, height)
                .short(258, 8, 8, 8).short(259, 1).short(262, 34892).long(273, start)
                .short(277, 3).long(278, height).long(279, pixels.count)
                .bytes(50706, Data([1, 4, 0, 0])).text(50708, "Camera")
                .fractions(50721, identity, type: 10)
                .fractions(50728, [(1, 1), (1, 1), (1, 1)]).short(50778, 21)
        }
    }

    /// Red, green, blue and yellow quarters, 64 pixels wide and 48 high. Kept as it is because
    /// not every system that reads AVIF writes it.
    static func avif() throws -> Data {
        let text = """
            AAAAIGZ0eXBhdmlmAAAAAE1pUHJhdmlmbWlhZm1pZjEAAAEhbWV0YQAAAAAAAAAhaGRscgAAAAAAAAAAcGlj\
            dAAAAAAAAAAAAAAAAAAAAAAkZGluZgAAABxkcmVmAAAAAAAAAAEAAAAMdXJsIAAAAAEAAAAOcGl0bQAAAAAA\
            AQAAACNpaW5mAAAAAAABAAAAFWluZmUCAAAAAAEAAGF2MDEAAAAAgWlwcnAAAABgaXBjbwAAABNjb2xybmNs\
            eAACAAIABoAAAAAMY2xsaQDLAEAAAAAUaXNwZQAAAAAAAABAAAAAMAAAAAlpcm90AAAAABBwaXhpAAAAAAMI\
            CAgAAAAMYXYxQ4EADAAAAAAZaXBtYQAAAAAAAAABAAEGgQIDBYaEAAAAHmlsb2MAAAAARAAAAQABAAAAAQAA\
            AVEAAABhAAAAAW1kYXQAAAAAAAAAcRIACg0AAAACr/ef/wIEBA0IMk4UAGSAAgggiNf/7PSs8HkKMJ9IE1cT\
            x7Hj7j6swTOWQxaN8vpSa1pIguq9c+jmHYqgDFZQj29sBIH9dxSc8yysE3elBKCSztNWGR8ruYM=
            """
        return try #require(Data(base64Encoded: text))
    }

    /// A HEIC or AVIF file that declares other dimensions than it has. It is for checks that
    /// decode nothing: Apple's scaler can hang on such a file.
    static func heif(_ file: Data, declaringWidth width: Int, height: Int) throws -> Data {
        var file = file
        // After the name of the box come its version and flags.
        let start = try #require(file.range(of: Data("ispe".utf8))).upperBound + 4
        let size = RawFields(.big).integer(width, 4) + RawFields(.big).integer(height, 4)
        file.replaceSubrange(start..<(start + 8), with: size)
        return file
    }

    /// Two pictures in one HEIC file, of which `primary` is the one to be shown. The second has
    /// a gain map.
    static func pair(
        _ pictures: [(image: CGImage, properties: [CFString: Any])], primary: Int
    ) throws -> Data {
        let output = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(output, UTType.heic.identifier as CFString, 2, nil)
        )
        for (image, properties) in pictures {
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        }
        CGImageDestinationAddAuxiliaryDataInfo(
            destination, GainMap.apple.kind,
            try info(for: .apple, width: 30, height: 20) as CFDictionary
        )
        try #require(CGImageDestinationFinalize(destination))
        var file = output as Data
        // ImageIO always makes it the first. The entry of a picture has a flag that hides it, as
        // the gain map is hidden, then its number, and eight bytes after the name its kind.
        var numbers: [Data] = []
        var rest = file[...]
        while let name = rest.range(of: Data("infe".utf8)) {
            let entry = file[name.upperBound...]
            if entry.dropFirst(3).first == 0, entry.dropFirst(8).starts(with: Data("hvc1".utf8)) {
                numbers.append(Data(entry.dropFirst(4).prefix(2)))
            }
            rest = entry
        }
        let choice = try #require(file.range(of: Data("pitm".utf8))).upperBound + 4
        try #require(numbers.count == pictures.count)
        file.replaceSubrange(choice..<(choice + 2), with: numbers[primary])
        return file
    }

    static func box(_ type: String, _ content: Data, declaring length: Int? = nil) -> Data {
        RawFields(.big).integer(length ?? content.count + 8, 4) + Data(type.utf8) + content
    }

    static func pdf() throws -> Data {
        let output = NSMutableData()
        var page = CGRect(x: 0, y: 0, width: 300, height: 200)
        let consumer = try #require(CGDataConsumer(data: output))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &page, nil))
        context.beginPDFPage(nil)
        context.fill(CGRect(x: 20, y: 20, width: 100, height: 100))
        context.endPDFPage()
        context.closePDF()
        return output as Data
    }

    /// A JPEG that declares other dimensions than it has. ImageIO turns away a file far too
    /// small for what it declares, which `padding` gets past.
    static func jpeg(declaringWidth width: Int, height: Int, padding: Int) throws -> Data {
        var file = try PhotoFixture(image: quarters(width: 60, height: 40)).data()
        let frame = try #require(file.range(of: Data([0xFF, 0xC0]))).lowerBound
        file.replaceSubrange(
            (frame + 5)..<(frame + 9),
            with: [height >> 8, height & 0xFF, width >> 8, width & 0xFF].map(UInt8.init)
        )
        file.append(Data(count: padding))
        return file
    }
}
