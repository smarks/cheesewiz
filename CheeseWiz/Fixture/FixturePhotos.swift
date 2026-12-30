#if DEBUG
    import CheeseWizCore
    import CoreGraphics
    import Foundation
    import ImageIO
    import UniformTypeIdentifiers

    /// Photo files for the UI tests, drawn here. A launch with `FIXTURE_PHOTOS` in its
    /// environment gets them where the system's panel for choosing files would open.
    enum FixturePhotos {
        static var areAskedFor: Bool {
            ProcessInfo.processInfo.environment["FIXTURE_PHOTOS"] != nil  // not displayed
        }

        /// Two photos, and a third whose file breaks off in the middle.
        static func files() throws -> [URL] {
            let wedge = try jpeg(red: 0.9, caption: "Wedge", takenOn: "2024:05:03 12:00:00")  // not displayed
            let rind = try jpeg(red: 0.4, caption: "Rind", takenOn: "2023:02:01 12:00:00")  // not displayed
            return try written([
                ("Wedge.jpg", wedge),  // not displayed
                ("Torn.jpg", wedge.prefix(wedge.count / 2)),  // not displayed
                ("Rind.jpg", rind),  // not displayed
            ])
        }

        #if os(iOS)
            static func taken() throws -> UIImage {
                let data = try jpeg(red: 0.7, caption: "", takenOn: nil)  // not displayed
                guard let picture = UIImage(data: data) else {
                    throw FixtureBookError.noFile("camera")  // not displayed
                }
                return picture
            }
        #endif

        /// Puts photos on the first cheese, on a new tasting of it and in the journal of a new
        /// batch: one of each, and two of the cheese itself.
        @MainActor
        static func add(to book: OpenBook) throws {
            guard let cheese = book.snapshot.cheeses.first,
                let tasting = book.change({ try $0.addTasting(to: cheese) }),
                let entry = book.change({ try $0.addJournalEntry(to: $0.addBatch(to: cheese)) })
            else { throw FixtureBookError.noFile("cheese") }  // not displayed
            let cut = try jpeg(
                red: 0.8, caption: "Cut open", takenOn: "2024:03:02 12:00:00", latitude: 46.7  // not displayed
            )
            let whole = try jpeg(red: 0.6, caption: "A whole wheel", takenOn: nil)  // not displayed
            let figs = try jpeg(
                red: 1, caption: "With figs", takenOn: "2025:09:07 12:00:00", latitude: 50.8  // not displayed
            )
            let curd = try jpeg(red: 0.9, caption: "", takenOn: "2022:01:05 12:00:00")  // not displayed
            let additions = try [
                ([cut, whole], PhotoOwner.cheese(cheese)), ([figs], .tasting(tasting)),
                ([curd], .journalEntry(entry)),
            ].map { photos, owner in
                (try written(photos.map { ("Photo.jpg", $0) }), owner)  // not displayed
            }
            Task {
                // In turn: the first to arrive is the one that stands for the page.
                for (files, owner) in additions {
                    await book.photoImports.add(files.map { ChosenPhoto($0) }, to: owner, in: book)
                        .value
                }
            }
        }

        /// Each in a folder of its own, so that two can have one name.
        private static func written(_ files: [(name: String, data: Data)]) throws -> [URL] {
            try files.map { name, data in
                let folder = URL.temporaryDirectory
                    .appending(path: "FixturePhotos-\(UUID().uuidString)")  // not displayed
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let address = folder.appending(path: name)
                try data.write(to: address)
                return address
            }
        }

        /// A round cheese with a wedge cut out of it.
        private static func jpeg(
            red: Double, caption: String, takenOn: String?, latitude: Double? = nil
        ) throws -> Data {
            let (width, height) = (1_200, 900)
            let output = NSMutableData()
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                ),
                let destination = CGImageDestinationCreateWithData(
                    output, UTType.jpeg.identifier as CFString, 1, nil
                )
            else { throw FixtureBookError.noFile(caption) }
            context.setFillColor(red: 0.2, green: 0.25, blue: 0.3, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.setFillColor(red: red, green: 0.7, blue: 0.3, alpha: 1)
            let middle = CGPoint(x: width / 2, y: height / 2)
            context.move(to: middle)
            context.addArc(
                center: middle, radius: 380, startAngle: 0.8, endAngle: 0, clockwise: false
            )
            context.fillPath()
            guard let picture = context.makeImage() else { throw FixtureBookError.noFile(caption) }
            var details: [CFString: Any] = [
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFImageDescription: caption]
            ]
            if let takenOn {
                details[kCGImagePropertyExifDictionary] = [
                    kCGImagePropertyExifDateTimeOriginal: takenOn
                ]
            }
            if let latitude {
                details[kCGImagePropertyGPSDictionary] = [
                    kCGImagePropertyGPSLatitude: latitude, kCGImagePropertyGPSLatitudeRef: "N",  // not displayed
                    kCGImagePropertyGPSLongitude: 5.9, kCGImagePropertyGPSLongitudeRef: "E",  // not displayed
                ]
            }
            CGImageDestinationAddImage(destination, picture, details as CFDictionary)
            guard CGImageDestinationFinalize(destination) else {
                throw FixtureBookError.noFile(caption)
            }
            return output as Data
        }
    }

    #if os(iOS)
        import SwiftUI

        /// A camera for the UI tests, since a simulator has none. A launch with
        /// `FIXTURE_CAMERA` in its environment has it, and may use it or not.
        enum FixtureCamera: String {
            case allowed
            case refused

            static var asked: FixtureCamera? {
                ProcessInfo.processInfo.environment["FIXTURE_CAMERA"].flatMap(Self.init)  // not displayed
            }

            var camera: Camera { Camera(isThere: true) { self == .allowed } }

            /// In place of the system's camera screen.
            struct Screen: View {
                let take: (ChosenPhoto) -> Void
                @Environment(\.dismiss) private var dismiss

                var body: some View {
                    Button {
                        do {
                            take(ChosenPhoto(taken: try FixturePhotos.taken(), details: [:]))
                        } catch {
                            preconditionFailure("\(error)")  // not displayed
                        }
                        dismiss()
                    } label: {
                        Text(verbatim: "Shutter")  // not displayed
                    }
                }
            }
        }
    #endif
#endif
