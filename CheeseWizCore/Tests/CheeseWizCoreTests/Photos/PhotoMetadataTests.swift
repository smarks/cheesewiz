import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import CheeseWizCore

/// What a stored original keeps and loses of what its file said.
extension PhotoTests {
    /// Stands in every field that has to go, and can be searched for in a file's bytes.
    private static let secret = "Valparaiso"

    private static func picture() throws -> CGImage {
        try PhotoFixture.noise(width: 300, height: 200)
    }

    private func original(of file: Data, cappedAt cap: Int = 4096) async throws -> Data {
        var settings = PhotoImporter.Settings()
        settings.longestOriginalSide = cap
        return try await PhotoImporter(settings: settings).read(file).original
    }

    // MARK: What goes

    /// The fields of a photo by a camera that tells all it knows, and some no camera has.
    private static var talkativeCamera: RawFields {
        let main = RawFields().text(270, secret).text(271, "Maker").text(272, "Test Camera")
            .short(274, 6).text(305, secret).text(315, "Some Artist").text(316, secret)
            .text(33432, "Some Owner of Rights").text(0xC123, secret)
        let exif = RawFields().fractions(0x829A, [(1, 125)]).fractions(0x829D, [(9, 5)])
            .short(0x8827, 640).text(0x9003, "2023:06:14 10:22:03").text(0x9011, "+02:00")
            .bytes(0x927C, Data("Maker\0\(secret)".utf8), type: 7)
            .bytes(0x9286, Data("ASCII\0\0\0\(secret)".utf8), type: 7)
            .fractions(0x920A, [(50, 1)]).text(0xA420, secret).text(0xA430, secret)
            .text(0xA431, secret).text(0xA433, "Lens Maker").text(0xA434, "Test Lens")
            .text(0xA435, secret).text(0xEA99, secret)
        let position = RawFields.position().bytes(27, Data(secret.utf8), type: 7)
            .text(29, PhotoFixture.placeDateStamp)
        return .photo(main, exif: exif, position: position)
    }

    private static let talkativePacket = RawJPEG.packet(
        namespaces: [
            "drone": "http://www.dji.com/drone-dji/1.0/",
            "Iptc4xmpCore": "http://iptc.org/std/Iptc4xmpCore/1.0/xmlns/",
            "Iptc4xmpExt": "http://iptc.org/std/Iptc4xmpExt/2008-02-29/",
            "dc": "http://purl.org/dc/elements/1.1/",
            "photoshop": "http://ns.adobe.com/photoshop/1.0/",
            "exif": "http://ns.adobe.com/exif/1.0/",
            "unheardOf": "http://example.com/unheard/of/",
        ],
        """
        <drone:GpsLatitude>\(secret)</drone:GpsLatitude>\
        <Iptc4xmpCore:CountryCode>\(secret)</Iptc4xmpCore:CountryCode>\
        <Iptc4xmpCore:Location>\(secret)</Iptc4xmpCore:Location>\
        <Iptc4xmpExt:LocationCreated><rdf:Bag><rdf:li rdf:parseType="Resource">\
        <Iptc4xmpExt:City>\(secret)</Iptc4xmpExt:City></rdf:li></rdf:Bag>\
        </Iptc4xmpExt:LocationCreated>\
        <Iptc4xmpExt:PersonInImage><rdf:Bag><rdf:li>\(secret)</rdf:li></rdf:Bag>\
        </Iptc4xmpExt:PersonInImage>\
        <dc:subject><rdf:Bag><rdf:li>\(secret)</rdf:li></rdf:Bag></dc:subject>\
        <photoshop:City>\(secret)</photoshop:City>\
        <exif:MeteringMode>\(secret)</exif:MeteringMode>\
        <unheardOf:Field>\(secret)</unheardOf:Field>
        """
    )

    /// The older kind of caption, as a photo agency writes it.
    private static var caption: Data {
        let big = RawFields(.big)
        let city = Data([0x1C, 2, 90]) + big.integer(secret.utf8.count, 2) + Data(secret.utf8)
        return RawJPEG.segment(
            0xED,
            Data("Photoshop 3.0\u{0}8BIM".utf8) + big.integer(0x0404, 2) + big.integer(0, 2)
                + big.integer(city.count, 4) + city + Data(count: city.count % 2)
        )
    }

    /// All that a stored file may say, apart from what ImageIO writes about the file itself.
    /// Written out again here, so that a field added to the list by mistake is noticed.
    private static let allowed: Set<String> = [
        "tiff:Orientation", "photoshop:DateCreated", "exif:SubsecTimeOriginal",
        "exif:OffsetTimeOriginal", "tiff:Make", "tiff:Model", "dc:creator", "dc:rights",
        "exifEX:LensMake", "exifEX:LensModel", "exifEX:LensSpecification", "exif:ExposureTime",
        "exif:FNumber", "exif:ExposureProgram", "exif:ISOSpeedRatings",
        "exifEX:PhotographicSensitivity", "exifEX:SensitivityType", "exif:ShutterSpeedValue",
        "exif:ApertureValue", "exif:MaxApertureValue", "exif:BrightnessValue",
        "exif:ExposureBiasValue", "exif:ExposureMode", "exif:MeteringMode", "exif:Flash",
        "exif:FocalLength", "exif:FocalLenIn35mmFilm", "exif:DigitalZoomRatio",
        "exif:SceneCaptureType", "exif:CustomRendered", "exifEX:CompositeImage",
        "exif:WhiteBalance", "exif:LightSource", "exif:GainControl", "exif:Contrast",
        "exif:Saturation", "exif:Sharpness",
    ]
    private static let aboutTheFile: Set<String> = [
        "iio:hasXMP", "tiff:TileLength", "tiff:TileWidth", "tiff:ResolutionUnit",
        "tiff:XResolution", "tiff:YResolution", "exif:ColorSpace", "exif:PixelXDimension",
        "exif:PixelYDimension", "exif:ExifVersion", "exif:FlashPixVersion",
        "exif:ComponentsConfiguration",
    ]

    /// Reads the file back, and searches it from end to end: HEIC holds its metadata, that of
    /// its layers included, as it is.
    private func expectNothingPrivate(
        in file: Data, sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        #expect(!file.contains(Self.secret), sourceLocation: sourceLocation)
        #expect(!file.contains(PhotoFixture.placeDateStamp), sourceLocation: sourceLocation)
        for tag in [2, 4] {
            let angle = try #require(RawFields.position().fields.first { $0.tag == tag }).value
            #expect(file.range(of: angle) == nil, sourceLocation: sourceLocation)
        }
        let opened = try OpenedPhoto(file)
        #expect(opened.type == UTType.heic.identifier, sourceLocation: sourceLocation)
        #expect(CGImageSourceGetCount(opened.source) == 1, sourceLocation: sourceLocation)
        for group in [kCGImagePropertyGPSDictionary, kCGImagePropertyMakerAppleDictionary] {
            #expect(opened.properties[group] == nil, sourceLocation: sourceLocation)
        }
        let others = opened.fieldNames.subtracting(Self.allowed).subtracting(Self.aboutTheFile)
        #expect(others.isEmpty, sourceLocation: sourceLocation)
    }

    /// Within the cap and over it.
    @Test(arguments: [4096, 200])
    func onlyWhatIsListedStaysOfAJPEG(cap: Int) async throws {
        let file = try RawJPEG.file(
            PhotoFixture(image: Self.picture()).data(),
            with: Self.talkativeCamera.segment, RawJPEG.segment(packet: Self.talkativePacket),
            Self.caption, RawJPEG.segment(0xE7, Data(Self.secret.utf8)),
            RawJPEG.segment(0xFE, Data(Self.secret.utf8))
        )
        let photo = try await PhotoImporter().read(file)
        #expect(photo.latitude == -33.5)
        #expect(photo.longitude == -70.25)

        let original = try await original(of: file, cappedAt: cap)
        try expectNothingPrivate(in: original)
        let opened = try OpenedPhoto(original)
        #expect(opened.width == min(cap, 300))
        #expect(opened.orientation == 6)
        let (exif, tiff) = (kCGImagePropertyExifDictionary, kCGImagePropertyTIFFDictionary)
        #expect(
            opened.property(exif, kCGImagePropertyExifDateTimeOriginal) as? String
                == "2023:06:14 10:22:03"
        )
        #expect(
            opened.property(exif, kCGImagePropertyExifOffsetTimeOriginal) as? String == "+02:00"
        )
        #expect(opened.property(exif, kCGImagePropertyExifExposureTime) as? Double == 0.008)
        #expect(opened.property(exif, kCGImagePropertyExifFNumber) as? Double == 1.8)
        #expect(opened.property(exif, kCGImagePropertyExifISOSpeedRatings) as? [Int] == [640])
        #expect(opened.property(exif, kCGImagePropertyExifFocalLength) as? Double == 50)
        #expect(opened.property(exif, kCGImagePropertyExifLensMake) as? String == "Lens Maker")
        #expect(opened.property(exif, kCGImagePropertyExifLensModel) as? String == "Test Lens")
        #expect(opened.property(tiff, kCGImagePropertyTIFFMake) as? String == "Maker")
        #expect(opened.property(tiff, kCGImagePropertyTIFFModel) as? String == "Test Camera")
        #expect(opened.property(tiff, kCGImagePropertyTIFFArtist) as? String == "Some Artist")
        #expect(
            opened.property(tiff, kCGImagePropertyTIFFCopyright) as? String
                == "Some Owner of Rights"
        )
    }

    @Test(arguments: [UTType.heic, .png, .tiff])
    func onlyWhatIsListedStaysOfOtherFiles(type: UTType) async throws {
        let metadata = try #require(
            CGImageMetadataCreateFromXMPData(Data(Self.talkativePacket.utf8) as CFData)
                .flatMap(CGImageMetadataCreateMutableCopy)
        )
        let extras: [(CFString, CFString, Any)] = [
            (
                kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal,
                "2023:06:14 10:22:03"
            ),
            (kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFModel, "Test Camera"),
            (kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFHostComputer, Self.secret),
            (kCGImagePropertyExifDictionary, kCGImagePropertyExifCameraOwnerName, Self.secret),
            (kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLatitude, 33.5),
            (kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLatitudeRef, "S"),
            (kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLongitude, 70.25),
            (kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLongitudeRef, "W"),
            (
                kCGImagePropertyGPSDictionary, kCGImagePropertyGPSDateStamp,
                PhotoFixture.placeDateStamp
            ),
        ]
        for (dictionary, key, value) in extras {
            try #require(
                CGImageMetadataSetValueMatchingImageProperty(
                    metadata, dictionary, key, value as CFTypeRef
                )
            )
        }
        let output = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil)
        )
        try CGImageDestinationAddImageAndMetadata(destination, Self.picture(), metadata, nil)
        try #require(CGImageDestinationFinalize(destination))
        let file = output as Data
        #expect(file.contains(Self.secret))

        let photo = try await PhotoImporter().read(file)
        #expect(photo.latitude == -33.5)
        #expect(photo.longitude == -70.25)
        try expectNothingPrivate(in: photo.original)
        let model = try OpenedPhoto(photo.original)
            .property(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFModel)
        #expect(model as? String == "Test Camera")
    }

    /// Phones append the seconds of video around a photo to it, and other things. Some files
    /// list further pictures, with fields of their own.
    @Test func whatComesWithThePictureIsNotStored() async throws {
        let picture = try PhotoFixture(image: Self.picture()).data()
        let still = try PhotoFixture(image: Self.picture(), type: .heic).data()
        let video = PhotoFixture.box("ftyp", Data("mp42\(Self.secret)".utf8))
        let second = RawJPEG.file(
            picture, with: Self.talkativeCamera.segment,
            RawJPEG.segment(packet: Self.talkativePacket)
        )
        let files = [
            picture + video, picture + second, RawJPEG.file(listing: [picture, second]),
            still + PhotoFixture.box("mpvd", video),
            still + PhotoFixture.box("uuid", Data(Self.secret.utf8)),
        ]
        for file in files {
            #expect(file.contains(Self.secret))
            try await expectNothingPrivate(in: original(of: file))
        }
    }

    /// The iOS simulator writes no depth.
    private static var layersOfAPortrait: [String] {
        #if targetEnvironment(simulator)
            [kCGImageAuxiliaryDataTypePortraitEffectsMatte as String]
        #else
            [
                kCGImageAuxiliaryDataTypePortraitEffectsMatte as String,
                kCGImageAuxiliaryDataTypeDisparity as String,
            ]
        #endif
    }

    @Test(arguments: layersOfAPortrait)
    func depthAndMattesAreNotStored(kind: String) async throws {
        let isDepth = kind == kCGImageAuxiliaryDataTypeDisparity as String
        let bytesPerPixel = isDepth ? 2 : 1
        let format =
            isDepth ? kCVPixelFormatType_DisparityFloat16 : kCVPixelFormatType_OneComponent8
        let layer: [CFString: Any] = [
            kCGImageAuxiliaryDataInfoData: Data(count: 150 * 100 * bytesPerPixel),
            kCGImageAuxiliaryDataInfoDataDescription: [
                "PixelFormat": format, "Width": 150, "Height": 100,
                "BytesPerRow": 150 * bytesPerPixel,
            ],
            kCGImageAuxiliaryDataInfoMetadata: CGImageMetadataCreateMutable(),
        ]
        let output = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(output, UTType.heic.identifier as CFString, 1, nil)
        )
        try CGImageDestinationAddImage(destination, Self.picture(), nil)
        CGImageDestinationAddAuxiliaryDataInfo(destination, kind as CFString, layer as CFDictionary)
        try #require(CGImageDestinationFinalize(destination))
        #expect(try OpenedPhoto(output as Data).hasLayer(kind as CFString))
        let original = try await original(of: output as Data)
        #expect(try !OpenedPhoto(original).hasLayer(kind as CFString))
    }

    /// sRGB, but for its copyright notice. The profiles of screens can name their owner.
    private static func talkativeProfile() throws -> CGColorSpace {
        var profile = try #require(CGColorSpace(name: CGColorSpace.sRGB)?.copyICCData()) as Data
        let notice = try #require(profile.range(of: Data("Hewlett-Packard Company".utf8)))
        profile.replaceSubrange(
            notice, with: Data(secret.utf8) + Data(count: notice.count - secret.count)
        )
        return try #require(CGColorSpace(iccData: profile as CFData))
    }

    @Test func colorProfileOfItsOwnIsNotStored() async throws {
        let space = try Self.talkativeProfile()
        let picture = try #require(
            PhotoFixture.flat((1, 0.5, 0), width: 300, height: 200).copy(colorSpace: space)
        )
        for type in [UTType.jpeg, .heic, .png, .tiff] {
            let file = try PhotoFixture(image: picture, type: type).data()
            let photo = try await PhotoImporter().read(file)
            for image in [photo.original, photo.thumbnail] {
                #expect(!image.contains(Self.secret))
                let color = try OpenedPhoto(image).color(across: 0.5, down: 0.5)
                let expected = try OpenedPhoto(file).color(across: 0.5, down: 0.5)
                #expect(zip(color, expected).allSatisfy { abs($0 - $1) < 0.03 })
            }
        }
    }

    // MARK: The gain map

    /// As bright as before, without the notes that the brightness of the first kind stands in.
    /// The picture is a plain one because ImageIO holds a detailed one with such notes to four
    /// times white, whatever they say.
    @Test(
        arguments: [(UTType.jpeg, 4096), (.jpeg, 200), (.heic, 4096), (.heic, 200)],
        PhotoFixture.GainMap.writable
    )
    func photoStaysHDR(
        file: (type: UTType, cap: Int), gainMap: PhotoFixture.GainMap
    ) async throws {
        let (type, cap) = file
        for (first, second) in [(1.5, 0.7), (1.2, 0.005), (0.5, 0.7), (0.5, 0.005)] {
            var fixture = try PhotoFixture(
                image: PhotoFixture.quarters(width: 300, height: 200), type: type, gainMap: gainMap
            )
            fixture.properties = PhotoFixture.place
            fixture.properties[kCGImagePropertyMakerAppleDictionary] = ["33": first, "48": second]
            let file = try fixture.data()
            let original = try await original(of: file, cappedAt: cap)
            try expectNothingPrivate(in: original)
            let opened = try OpenedPhoto(original)
            #expect(opened.hasLayer(gainMap.kind))
            // The iOS simulator shows no photo brighter than white.
            #if !targetEnvironment(simulator)
                let expected = try OpenedPhoto(file).headroom()
                #expect(expected > 1.5)
                #expect(try abs(opened.headroom() - expected) < 0.01 * expected)
            #endif
        }
    }

    @Test func gainMapKeepsOnlyItsNumbers() throws {
        for (gainMap, name) in [(PhotoFixture.GainMap.apple, "HDRGainMap"), (.iso, "HDRToneMap")] {
            var info = try PhotoFixture.info(for: gainMap, width: 30, height: 20)
            let key = kCGImageAuxiliaryDataInfoMetadata
            let packet = Data(Self.talkativePacket.utf8) as CFData
            let mixed = try #require(
                CGImageMetadataCreateFromXMPData(packet).flatMap(CGImageMetadataCreateMutableCopy)
            )
            let namespace = "http://ns.apple.com/\(name)/1.0/" as CFString
            CGImageMetadataRegisterNamespaceForPrefix(mixed, namespace, name as CFString, nil)
            let (version, headroom) =
                gainMap == .apple
                ? ("HDRGainMapVersion", "HDRGainMapHeadroom") : ("Version", "BaseHeadroom")
            for (field, value) in [(version, "1"), ("Unknown", "33.5"), (headroom, Self.secret)] {
                let path = "\(name):\(field)" as CFString
                #expect(CGImageMetadataSetValueWithPath(mixed, nil, path, value as CFString))
            }
            info[key] = mixed
            info["Unknown" as CFString] = Self.secret
            let first = try #require(GainMap(kind: gainMap.kind, info: info, properties: [:]))
            let kept = try #require(first.info as? [CFString: Any])
            #expect(kept.count == 4)
            #expect(kept["Unknown" as CFString] == nil)
            var paths: [String] = []
            let metadata = try #require(kept[key] as CFTypeRef?) as! CGImageMetadata
            CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, nil) { path, _ in
                paths.append(path as String)
                return true
            }
            #expect(paths == ["\(name):\(version)"])

            info[kCGImageAuxiliaryDataInfoColorSpace] = try Self.talkativeProfile()
            let map = try #require(GainMap(kind: gainMap.kind, info: info, properties: [:]))
            #expect((map.info as? [CFString: Any])?.count == 3)
        }
    }

    private typealias Number = (gainMap: PhotoFixture.GainMap, path: String, texts: [String])

    private static let possible: [Number] = [
        (.apple, "HDRGainMap:HDRGainMapHeadroom", ["1", "2.5", "8"]),
        (.iso, "HDRToneMap:AlternateHeadroom", ["0", "3", "10"]),
    ]
    private static let impossible: [Number] = [
        (.apple, "HDRGainMap:HDRGainMapHeadroom", ["nan", "inf", "1e999", "0.5", "-2", "1e30"]),
        (.iso, "HDRToneMap:AlternateHeadroom", ["nan", "-inf", "-1", "1e30"]),
        (.iso, "HDRToneMap:BaseHeadroom", ["-1"]),
        (.iso, "HDRToneMap:ChannelMetadata[1].GainMapMax", ["nan", "inf"]),
    ]

    @Test func gainMapWithANumberThatCannotBeRightIsNone() throws {
        for (numbers, isTaken) in [(Self.possible, true), (Self.impossible, false)] {
            for (gainMap, path, texts) in numbers {
                for text in texts {
                    var info = try PhotoFixture.info(for: gainMap, width: 30, height: 20)
                    let key = kCGImageAuxiliaryDataInfoMetadata
                    let metadata = try #require(info[key] as CFTypeRef?) as! CGImageMetadata
                    let changed = try #require(CGImageMetadataCreateMutableCopy(metadata))
                    let isSet = CGImageMetadataSetValueWithPath(
                        changed, nil, path as CFString, text as CFString
                    )
                    try #require(isSet)
                    info[key] = changed
                    let map = GainMap(kind: gainMap.kind, info: info, properties: [:])
                    #expect((map != nil) == isTaken, "\(path) \(text)")
                }
            }
        }
    }

    /// A second note below zero would make the photo more than 8 times as bright as white, and is
    /// held to that. With a first note of zero, ImageIO shows the file itself no brighter than
    /// white.
    @Test func outlyingNotesKeepTheGainMapWithinItsLimits() async throws {
        let cases = [(1.5, 0.0, 8.0), (1.5, -0.0001, 8.0), (1.5, -1.0, 8.0), (0.0, 0.2, 1.0)]
        for (first, second, expected) in cases {
            let file = try PhotoFixture(
                image: PhotoFixture.quarters(width: 300, height: 200), type: .heic,
                properties: [kCGImagePropertyMakerAppleDictionary: ["33": first, "48": second]],
                gainMap: .apple
            ).data()
            let original = try await OpenedPhoto(original(of: file))
            #expect(original.hasLayer(kCGImageAuxiliaryDataTypeHDRGainMap))
            // The iOS simulator shows no photo brighter than white.
            #if !targetEnvironment(simulator)
                let headroom = try Double(original.headroom())
                #expect(abs(headroom - expected) < 0.001, "\(first) \(second)")
            #endif
        }
    }

    /// Reading a map decodes it whole, so its size is limited like that of the picture.
    @Test func gainMapLargerThanTheStoredPictureIsLeftOut() async throws {
        // Half as wide as the picture.
        let file = try PhotoFixture(image: Self.picture(), type: .heic, gainMap: .apple).data()
        let kind = kCGImageAuxiliaryDataTypeHDRGainMap
        #expect(try await OpenedPhoto(original(of: file, cappedAt: 150)).hasLayer(kind))
        #expect(try await !OpenedPhoto(original(of: file, cappedAt: 149)).hasLayer(kind))
    }

    // MARK: Several pictures in one file

    /// Each has fields of its own.
    @Test func pictureThatIsShownIsTheOneThatCounts() async throws {
        func fields(_ latitude: Double, _ zone: String, _ artist: String) -> [CFString: Any] {
            [
                kCGImagePropertyGPSDictionary: [
                    kCGImagePropertyGPSLatitude: latitude, kCGImagePropertyGPSLatitudeRef: "N",
                    kCGImagePropertyGPSLongitude: 6.25, kCGImagePropertyGPSLongitudeRef: "E",
                ] as [CFString: Any],
                kCGImagePropertyExifDictionary: [
                    kCGImagePropertyExifDateTimeOriginal: "2023:06:14 10:22:03",
                    kCGImagePropertyExifOffsetTimeOriginal: zone,
                ],
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: artist],
            ]
        }
        let pictures: [(CGImage, [CFString: Any])] = [
            (try PhotoFixture.flat((1, 0, 0), width: 60, height: 40), fields(11, "+01:00", "Red")),
            (try PhotoFixture.flat((0, 0, 1), width: 60, height: 40), fields(22, "+09:00", "Blue")),
        ]
        let expected = [
            (latitude: 11.0, takenOn: "2023-06-14T09:22:03Z", artist: "Red", blue: 0.0),
            (latitude: 22.0, takenOn: "2023-06-14T01:22:03Z", artist: "Blue", blue: 1.0),
        ]
        for (primary, expected) in expected.enumerated() {
            let file = try PhotoFixture.pair(pictures, primary: primary)
            let photo = try await PhotoImporter().read(file)
            #expect(photo.latitude == expected.latitude)
            #expect(photo.takenOn == (try Date(expected.takenOn, strategy: .iso8601)))
            #expect(photo.credit == expected.artist)
            let hasGainMap = try OpenedPhoto(photo.original)
                .hasLayer(kCGImageAuxiliaryDataTypeHDRGainMap)
            #expect(hasGainMap == (primary == 1))
            for image in [photo.original, photo.thumbnail] {
                let color = try OpenedPhoto(image).color(across: 0.5, down: 0.5)
                #expect(abs(color[2] - expected.blue) < 0.2)
            }
        }
    }

    /// ImageIO once ended the process over a file whose main picture is marked hidden.
    @Test func fileWithAHiddenPictureDoesNoHarm() async throws {
        let properties = PhotoFixture.camera.merging(PhotoFixture.place) { camera, _ in camera }
        let whole = try PhotoFixture(
            image: Self.picture(), type: .heic, properties: properties, gainMap: .apple
        ).data()
        var entry = whole.startIndex
        var entryCount = 0
        while let name = whole[entry...].range(of: Data("infe".utf8)) {
            entry = name.upperBound
            entryCount += 1
            var file = whole
            // The last of the three bytes of flags, which follow the version.
            file[entry + 3] |= 1
            let original: Data
            do throws(PhotoImportError) {
                original = try await PhotoImporter().read(file).original
            } catch {
                #expect(error == .damaged)
                continue
            }
            try expectNothingPrivate(in: original)
        }
        #expect(entryCount >= 4)
    }
}
