import CoreGraphics
import Foundation
import OSLog
import Synchronization
import Testing

@testable import CheeseWizCore

/// How a photo is asked for, and what is printed under it or instead of it.
@Suite(.timeLimit(.minutes(1)))
struct SharedPhotoTests {
    private typealias Fixtures = SharingFixtures

    private struct Unreadable: Error {}

    /// Counts originals: how many were asked for, and how many were in memory at once.
    private final class Originals: Sendable {
        private struct Counts {
            var asked = 0
            var inMemory = 0
            var mostInMemory = 0
        }

        private let counts = Mutex(Counts())
        var asked: Int { counts.withLock { $0.asked } }
        var mostInMemory: Int { counts.withLock { $0.mostInMemory } }

        /// - Returns: How many have been asked for so far.
        @discardableResult func ask() -> Int {
            counts.withLock {
                $0.asked += 1
                $0.inMemory += 1
                $0.mostInMemory = max($0.mostInMemory, $0.inMemory)
                return $0.asked
            }
        }

        func letGo() { counts.withLock { $0.inMemory -= 1 } }
    }

    // MARK: A photo that cannot be read

    @Test(arguments: Theme.all.map(\.id), PaperColor.allCases)
    func aPhotoThatCannotBeReadKeepsItsPlace(
        themeIdentifier: String,
        paperColor: PaperColor
    ) async throws {
        let theme = try #require(Theme.all.first { $0.id == themeIdentifier })
        let cheese = SharedCheese(
            name: "Edam",
            image: SharedPhoto(caption: "Rind", credit: "Ada, CC BY 4.0") { throw Unreadable() },
            photos: [
                try Fixtures.photo(caption: "First"),
                SharedPhoto(caption: "Second") { Data("no image".utf8) },
                try Fixtures.photo(caption: "Third"),
            ]
        )
        let printed = try PrintedDocument(
            await Fixtures.renderer(theme: theme, paperColor: paperColor).pdf(of: cheese)
        )
        // PDFKit puts what is centered after what starts at the margin.
        #expect(
            printed.lines(ofPage: 0) == [
                "Edam", "Ada, CC BY 4.0", "Rind", "Photo missing", "Edam 1 of 2",
            ]
        )
        #expect(printed.images.map(\.page) == [1, 1])

        // The frame has a color of its own, all around the label, and stands over the
        // caption, between the photos on both sides.
        let label = try printed.area(of: "Photo missing", onPage: 1)
        let page = try printed.color(ofPage: 1, at: CGPoint(x: 1, y: 1))
        for point in [
            CGPoint(x: label.minX - 8, y: label.midY), CGPoint(x: label.maxX + 8, y: label.midY),
            CGPoint(x: label.midX, y: label.minY - 8), CGPoint(x: label.midX, y: label.maxY + 8),
        ] {
            #expect(try printed.color(ofPage: 1, at: point) != page, "\(point)")
        }
        let captions = try ["First", "Second", "Third"].map { try printed.area(of: $0, onPage: 1) }
        #expect(label.minY > captions[1].maxY)
        #expect(captions[0].maxX < captions[1].minX && captions[1].maxX < captions[2].minX)
        #expect(label.minX > printed.images[0].area.maxX)
        #expect(label.maxX < printed.images[1].area.minX)
    }

    /// Twelve words need several lines, and ninety need smaller letters too.
    @Test(arguments: [12, 90])
    func aLongLabelStaysInsideTheMissingPhoto(count: Int) async throws {
        let words = Fixtures.words(count)
        var labels = Fixtures.labels
        labels.missingPhoto = words.joined(separator: " ")
        let renderer = Fixtures.renderer(labels: labels)
        let photo = SharedPhoto(caption: "Under") { throw Unreadable() }
        let printed = try PrintedDocument(
            await renderer.pdf(of: SharedCheese(name: "", photos: [photo]))
        )
        let column = PageLayout(.letter).body.divided(into: PageLayout.photosAcross)[0]
        let caption = try printed.area(of: "Under", onPage: 0)
        for word in words {
            let area = try printed.area(of: word, onPage: 0)
            #expect(area.minX > column.left && area.maxX < column.right, "\(area)")
            #expect(area.minY > caption.maxY, "\(area)")
        }
    }

    /// A reader can send the log of a device, so it says what went wrong and not with what.
    @Test func theLogTellsWhyAPhotoIsMissingAndNotWhichOne() async throws {
        let start = Date()
        let cheese = SharedCheese(
            name: "Private name",
            photos: [
                SharedPhoto(caption: "Private caption", credit: "Private credit") {
                    try Data(contentsOf: URL(filePath: "/nowhere/Private file.jpeg"))
                },
                SharedPhoto { Data("no image".utf8) },
            ]
        )
        _ = try await Fixtures.renderer().pdf(of: cheese)
        // A share that is given up is not a photo that cannot be read.
        let cancelled = Task {
            let photo = SharedPhoto {
                withUnsafeCurrentTask { $0?.cancel() }
                throw CancellationError()
            }
            return try await Fixtures.renderer().pdf(of: SharedCheese(name: "", photos: [photo]))
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }

        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let entries = try store.getEntries(
            at: store.position(date: start),
            matching: NSPredicate(format: "subsystem == %@", "CheeseWizCore")
        )
        let messages = entries.map(\.composedMessage)
        #expect(messages.contains { $0.contains("NSCocoaErrorDomain 260") }, "\(messages)")
        #expect(messages.contains { $0.contains("NotAnImage") }, "\(messages)")
        #expect(!messages.contains { $0.contains("Private") }, "\(messages)")
        #expect(!messages.contains { $0.contains("Cancel") }, "\(messages)")
    }

    // MARK: Credits

    @Test func aCreditIsPrintedUnderEveryPhoto() async throws {
        let credits = ["Ada, CC BY 4.0", "Ben, CC0", "Cleo, CC BY 3.0"]
        let recipe = SharedRecipe(
            name: "Tart",
            image: try Fixtures.photo(caption: "Baked", credit: credits[1])
        )
        let cheese = SharedCheese(
            name: "Edam",
            image: try Fixtures.photo(credit: credits[0]),
            recipes: [recipe],
            photos: [try Fixtures.photo(caption: "Wheel", credit: credits[2])]
        )
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        #expect(printed.lines(ofPage: 0) == ["Edam", credits[0], "Edam 1 of 3"])
        #expect(
            printed.lines(ofPage: 1) == ["Recipes", "Tart", credits[1], "Baked", "Edam 2 of 3"]
        )
        #expect(printed.lines(ofPage: 2) == ["Photos", credits[2], "Wheel", "Edam 3 of 3"])
        try #require(printed.images.count == 3)
        for (page, credit) in credits.enumerated() {
            let area = try printed.area(of: credit, onPage: page)
            #expect(area.maxY <= printed.images[page].area.minY, "\(credit)")
        }
    }

    /// Moves the photo down the page a line at a time, past the foot and on.
    @Test func aCreditIsOnThePageOfItsPhoto() async throws {
        let caption = "One\nTwo\nThree\nFour"
        var pages = Set<Int>()
        for count in 24...44 {
            let tasting = SharedTasting(
                date: "1 May",
                notes: Fixtures.words(count).joined(separator: "\n"),
                photos: [try Fixtures.photo(caption: caption, credit: "Ada, CC BY 4.0")]
            )
            let cheese = SharedCheese(name: "Edam", tastings: [tasting])
            let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
            let page = try #require(printed.images.first).page
            #expect(printed.lines(ofPage: page).contains("Ada, CC BY 4.0"), "\(count) lines")
            pages.insert(page)
        }
        // It has to have crossed the foot of a page for this to have tested it.
        #expect(pages == [1, 2])
    }

    /// From a caption of one line to one that is longer than a page.
    @Test func aLongCaptionPartsNeitherTheCreditNorTheHeadingFromThePhoto() async throws {
        let credit = "Ada, CC BY 4.0"
        for count in 1...70 {
            let photo = try Fixtures.photo(
                width: 400,
                height: 400,
                caption: Fixtures.words(count).joined(separator: "\n"),
                credit: credit
            )
            let cheese = SharedCheese(
                name: "Edam",
                tastings: [SharedTasting(date: "1 May", photos: [photo])],
                photos: [photo]
            )
            let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
            try #require(printed.images.count == 2)
            for (image, heading) in zip(printed.images, ["Tastings", "Photos"]) {
                let lines = printed.lines(ofPage: image.page)
                #expect(lines.contains(credit), "\(count) lines")
                #expect(lines.first == heading, "\(count) lines: \(lines)")
                let area = try printed.area(of: credit, onPage: image.page)
                #expect(image.area.minY - area.maxY < 10, "\(count) lines")
            }
        }
    }

    // MARK: Asking for originals

    @Test func oneOriginalIsInMemoryAtATime() async throws {
        let originals = Originals()
        let image = try Fixtures.image(width: 1_200, height: 900)
        let photo = SharedPhoto {
            let bytes = UnsafeMutableRawBufferPointer.allocate(
                byteCount: image.count,
                alignment: 1
            )
            bytes.copyBytes(from: image)
            originals.ask()
            return Data(
                bytesNoCopy: try #require(bytes.baseAddress),
                count: bytes.count,
                deallocator: .custom { _, _ in
                    bytes.deallocate()
                    originals.letGo()
                }
            )
        }
        let cheese = SharedCheese(
            name: "Edam",
            image: photo,
            map: photo,
            photos: [SharedPhoto](repeating: photo, count: 20)
        )
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        #expect(printed.images.count == 22)
        #expect(originals.asked == 22)
        #expect(originals.mostInMemory == 1)
    }

    // MARK: Cancelling

    @Test(arguments: [true, false])
    func cancellingStopsBeforeTheNextPhoto(theOriginalIsStillGiven: Bool) async throws {
        let originals = Originals()
        let image = try Fixtures.image(width: 60, height: 40)
        let photo = SharedPhoto {
            // The second photo of the second row.
            if originals.ask() == 5 {
                withUnsafeCurrentTask { $0?.cancel() }
                if !theOriginalIsStillGiven { throw Unreadable() }
            }
            return image
        }
        let cheese = SharedCheese(
            name: "Edam",
            photos: [SharedPhoto](repeating: photo, count: 12)
        )
        let work = Task { try await Fixtures.renderer().pdf(of: cheese) }
        await #expect(throws: CancellationError.self) { try await work.value }
        #expect(originals.asked == 5)
    }

    @Test func cancellingStopsAtAPage() async throws {
        let drawing = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await Fixtures.renderer().pdf(of: SharedCheese(name: "Edam"))
        }
        await #expect(throws: CancellationError.self) { try await drawing.value }

        let words = Fixtures.words(5_000).joined(separator: " ")
        let layingOut = Task {
            let style = await PaperStyle(.notebook, paperColor: .theme)
            var flow = PageFlow(PageLayout(.letter))
            withUnsafeCurrentTask { $0?.cancel() }
            try flow.add(StyledText(words, as: .body, in: style))
        }
        await #expect(throws: CancellationError.self) { try await layingOut.value }
    }
}
