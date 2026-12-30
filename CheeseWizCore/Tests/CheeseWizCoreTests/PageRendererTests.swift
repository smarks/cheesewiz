import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing

@testable import CheeseWizCore

// The time limit is for a renderer that waits for something that never comes, as a system
// color asked for away from the main thread once did.
@Suite(.timeLimit(.minutes(1)))
struct PageRendererTests {
    private typealias Fixtures = SharingFixtures

    // MARK: What each document holds

    @Test(arguments: Theme.all.map(\.id), PaperSize.allCases)
    func aCheesePageHoldsItsPartsInOrder(
        themeIdentifier: String,
        paperSize: PaperSize
    ) async throws {
        let theme = try #require(Theme.all.first { $0.id == themeIdentifier })
        let cheese = SharedCheese(
            name: "Comté",
            image: try Fixtures.photo(width: 300, height: 200),
            map: try Fixtures.photo(width: 200, height: 200),
            about: "Pressed, cooked cow's milk cheese.",
            attributes: [
                SharedAttribute(label: "Milk", values: ["Cow"]),
                SharedAttribute(label: "Texture", values: ["Firm", "Dense"]),
            ],
            tags: ["holiday board", "favorite"],
            recipes: [Fixtures.recipe],
            photos: try Fixtures.photos(2) { "Caption \($0)" }
        )
        let printed = try PrintedDocument(
            await Fixtures.renderer(theme: theme, paperSize: paperSize).pdf(of: cheese)
        )

        try #require(printed.pageCount == 3)
        #expect(
            printed.lines(ofPage: 0) == [
                "Comté", "Description", "Pressed, cooked cow's milk cheese.", "Attributes",
                "Milk Cow", "Texture Firm Dense", "Tags holiday board favorite", "Comté 1 of 3",
            ]
        )
        #expect(
            printed.lines(ofPage: 1) == [
                "Recipes", "Fondue", "Dish", "Cheeses Comté Gruyère", "Ingredients",
                "300 g Comté", "1 clove garlic", "Steps", "Rub the pot.", "Melt the cheese.",
                "Comté 2 of 3",
            ]
        )
        #expect(printed.lines(ofPage: 2) == ["Photos", "Caption 0 Caption 1", "Comté 3 of 3"])
        #expect(printed.images.map(\.page) == [0, 0, 2, 2])
        for index in 0..<printed.pageCount {
            let size = printed.document.page(at: index)?.bounds(for: .mediaBox).size
            #expect(size == paperSize.size)
        }
    }

    @Test func paperSizesAreTheStandardOnes() {
        #expect(PaperSize.letter.size == CGSize(width: 8.5 * 72, height: 11 * 72))
        #expect(abs(PaperSize.a4.size.width - 210 / 25.4 * 72) < 0.01)
        #expect(abs(PaperSize.a4.size.height - 297 / 25.4 * 72) < 0.01)
    }

    @Test func tastingsAndMakesArePrintedWhenGiven() async throws {
        let cheese = SharedCheese(
            name: "Tomme",
            tastings: [Fixtures.tasting],
            batches: [Fixtures.batch]
        )
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        try #require(printed.pageCount == 3)
        #expect(
            printed.lines(ofPage: 1) == [
                "Tastings", "14 Dec 2026", "★★★★★", "Bought Saturday market",
                "Brown butter, crystals.", "Tomme 2 of 3",
            ]
        )
        #expect(
            printed.lines(ofPage: 2) == [
                "Makes", "Batch of 3 Oct 2026", "Made on 3 Oct 2026", "Recipe Alpine tomme",
                "Milk source Raw cow, local dairy", "Aging 78 days", "Journal",
                "4 Oct 2026 Pressed overnight.", "5 Oct 2026 Out of the brine.", "6 Oct 2026",
                "Verdict",
                "Opened 20 Dec 2026", "★★★★☆", "Supple, a little sharp.", "Tomme 3 of 3",
            ]
        )
    }

    @Test func aRecipeIsADocument() async throws {
        var recipe = Fixtures.recipe
        recipe.image = try Fixtures.photo(width: 300, height: 200)
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: recipe))
        try #require(printed.pageCount == 1)
        #expect(printed.images.count == 1)
        #expect(
            printed.lines(ofPage: 0) == [
                "Fondue", "Dish", "Cheeses Comté Gruyère", "Ingredients", "300 g Comté",
                "1 clove garlic", "Steps", "Rub the pot.", "Melt the cheese.", "Fondue 1 of 1",
            ]
        )
    }

    /// On a cheese's page a recipe's name is a heading, so its parts have to be less than
    /// that and still more than what is under them.
    @Test(arguments: Theme.all.map(\.id))
    func thePartsOfAnEntryHaveHeadings(themeIdentifier: String) async throws {
        let theme = try #require(Theme.all.first { $0.id == themeIdentifier })
        let cheese = SharedCheese(
            name: "Edam",
            recipes: [Fixtures.recipe],
            batches: [Fixtures.batch]
        )
        let printed = try PrintedDocument(await Fixtures.renderer(theme: theme).pdf(of: cheese))
        for (page, name, parts, text) in [
            (1, "Fondue", ["Ingredients", "Steps"], "Rub the pot."),
            (2, "Batch of", ["Journal", "Verdict"], "Pressed overnight."),
        ] {
            let nameSize = try printed.fontSize(of: name, onPage: page)
            let textSize = try printed.fontSize(of: text, onPage: page)
            for part in parts {
                let size = try printed.fontSize(of: part, onPage: page)
                #expect(size < nameSize && size > textSize, "\(part): \(size)")
            }
        }
    }

    @Test(arguments: Theme.all.map(\.id))
    func aLineIsDrawnUnderAHeading(themeIdentifier: String) async throws {
        let theme = try #require(Theme.all.first { $0.id == themeIdentifier })
        let printed = try PrintedDocument(
            await Fixtures.renderer(theme: theme)
                .pdf(of: SharedCheese(name: "Edam", about: "Pressed."))
        )
        let heading = try printed.area(of: "Description", onPage: 0)
        let text = try printed.area(of: "Pressed.", onPage: 0)
        let column = PageLayout(.letter).body
        for left in [column.left, column.right - 10] {
            let between = CGRect(
                x: left, y: text.maxY, width: 10, height: heading.minY - text.maxY
            )
            #expect(try printed.contrast(ofPage: 0, in: between) > 1.05, "\(left)")
        }
    }

    @Test func aLineBreakInTheFooterIsASpace() async throws {
        var labels = Fixtures.labels
        labels.pageNumber = { "Page \($0)\nof \($1)" }
        let printed = try PrintedDocument(
            await Fixtures.renderer(labels: labels)
                .pdf(of: SharedCheese(name: "Comté\nvieux", about: "Text."))
        )
        #expect(printed.lines(ofPage: 0).last == "Comté vieux Page 1 of 1")
        // Seen, and not only read: a line break takes no room on a line. The name is at the
        // top of the page too, so the space is measured in the page number.
        let one = try printed.area(of: "Page 1", onPage: 0)
        let rest = try printed.area(of: "of 1", onPage: 0)
        #expect(rest.minX - one.maxX > 1, "\(one) \(rest)")
    }

    @Test func aBatchIsADocument() async throws {
        var batch = Fixtures.batch
        batch.journal[0].photos = try Fixtures.photos(4)
        let printed = try PrintedDocument(
            await Fixtures.renderer().pdf(of: batch, cheese: "Tomme de Savoie")
        )
        try #require(printed.pageCount == 1)
        #expect(printed.images.count == 4)
        #expect(
            printed.lines(ofPage: 0) == [
                "Batch of 3 Oct 2026", "Tomme de Savoie", "Made on 3 Oct 2026",
                "Recipe Alpine tomme", "Milk source Raw cow, local dairy", "Aging 78 days",
                "Journal", "4 Oct 2026 Pressed overnight.", "5 Oct 2026 Out of the brine.",
                "6 Oct 2026", "Verdict", "Opened 20 Dec 2026", "★★★★☆", "Supple, a little sharp.",
                "Tomme de Savoie 1 of 1",
            ]
        )
    }

    @Test(arguments: Theme.all.map(\.id), PaperColor.allCases)
    func everyTextStandsOutFromWhatIsBehindIt(
        themeIdentifier: String,
        paperColor: PaperColor
    ) async throws {
        struct Unreadable: Error {}
        let theme = try #require(Theme.all.first { $0.id == themeIdentifier })
        let cheese = SharedCheese(
            name: "Comté",
            image: SharedPhoto(caption: "Rind") { throw Unreadable() },
            about: "Pressed and cooked.",
            attributes: [SharedAttribute(label: "Texture", values: ["Firm"])]
        )
        let printed = try PrintedDocument(
            await Fixtures.renderer(theme: theme, paperColor: paperColor).pdf(of: cheese)
        )
        for text in [
            "Comté", "Photo missing", "Rind", "Description", "Pressed and cooked.", "Texture",
            "Firm", "1 of 1",
        ] {
            let contrast = try printed.contrast(ofPage: 0, in: printed.area(of: text, onPage: 0))
            // What WCAG 2.1 asks of ordinary text.
            #expect(contrast >= 4.5, "\(text): \(contrast)")
        }
    }

    // MARK: Missing parts

    @Test func missingPartsLeaveNoLabel() async throws {
        let cheese = SharedCheese(
            name: "Feta",
            about: " \n",
            attributes: [SharedAttribute(label: "Milk", values: [" "])],
            tags: [""]
        )
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        #expect(printed.lines(ofPage: 0) == ["Feta", "Feta 1 of 1"])
        #expect(printed.pageCount == 1)

        let batch = SharedBatch(
            name: "Batch",
            journal: [SharedJournalEntry(date: "")],
            verdict: SharedVerdict()
        )
        let printedBatch = try PrintedDocument(
            await Fixtures.renderer().pdf(of: batch, cheese: "")
        )
        #expect(printedBatch.lines(ofPage: 0) == ["Batch", "1 of 1"])
    }

    @Test func aCheeseWithNothingIsStillAPage() async throws {
        let printed = try PrintedDocument(
            await Fixtures.renderer().pdf(of: SharedCheese(name: ""))
        )
        #expect(printed.pageCount == 1)
        #expect(printed.lines(ofPage: 0) == ["1 of 1"])
    }

    // MARK: Long parts

    @Test(arguments: PaperSize.allCases)
    func aLongDescriptionLosesNoWord(paperSize: PaperSize) async throws {
        let words = Fixtures.words(5_000)
        let paragraphs = stride(from: 0, to: words.count, by: 90).map {
            words[$0..<min($0 + 90, words.count)].joined(separator: " ")
        }
        let cheese = SharedCheese(
            name: "Stilton",
            about: paragraphs.joined(separator: "\n\n"),
            attributes: [SharedAttribute(label: "Milk", values: ["Cow"])]
        )
        let printed = try PrintedDocument(
            await Fixtures.renderer(paperSize: paperSize).pdf(of: cheese)
        )
        #expect(printed.pageCount > 5)
        #expect(Fixtures.words(in: printed.allText) == words)
        #expect(printed.text(ofPage: printed.pageCount - 1).contains("Milk Cow"))
        try expectTextInsideTheMargins(of: printed)
    }

    @Test func aLongIngredientListLosesNoLine() async throws {
        let ingredients = Fixtures.words(200).map { "\($0) grams of something" }
        let recipe = SharedRecipe(
            name: "Everything",
            ingredients: ingredients.joined(separator: "\n"),
            steps: "Mix."
        )
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: recipe))
        let lines = (0..<printed.pageCount).flatMap(printed.lines)
        #expect(lines.filter { $0.hasSuffix("grams of something") } == ingredients)
        #expect(printed.pageCount > 3)
        try expectTextInsideTheMargins(of: printed)
    }

    @Test func aLongNameWrapsAndIsCutOnlyInTheFooter() async throws {
        let words = Fixtures.words(24)
        let cheese = SharedCheese(name: words.joined(separator: " "), about: "Short.")
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        let lines = printed.lines(ofPage: 0)
        let nameLines = lines.prefix { $0 != "Description" }
        #expect(nameLines.count >= 3)
        #expect(Fixtures.words(in: nameLines.joined(separator: " ")) == words)
        let footer = try #require(lines.last)
        #expect(footer.hasPrefix(words[0]))
        #expect(!footer.contains(words[23]))
        #expect(footer.hasSuffix("1 of 1"))
    }

    /// Every other place that takes text, with more of it than a page holds.
    @Test func noPartIsLostHoweverLong() async throws {
        let words = Fixtures.words(9_000)
        func text(_ part: Int) -> String {
            words[(part * 1_000)..<((part + 1) * 1_000)].joined(separator: " ")
        }
        let cheese = SharedCheese(
            name: text(0),
            attributes: [SharedAttribute(label: text(1), values: [text(2)])],
            tags: words[3_000..<4_000].map(\.self),
            tastings: [
                SharedTasting(date: text(4), rating: text(5), bought: text(6), notes: text(7))
            ],
            photos: [
                try Fixtures.photo(width: 90, caption: text(8))
            ]
        )
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        let found = (0..<printed.pageCount).flatMap { page in
            // Without the footer, which repeats the name.
            Fixtures.words(in: printed.lines(ofPage: page).dropLast().joined(separator: "\n"))
        }
        // A label and its value run side by side across pages, so their words alternate.
        #expect(found.count == words.count)
        #expect(found.sorted() == words)
        try expectTextInsideTheMargins(of: printed)
    }

    /// Moves the headings down the page a point at a time, past the foot and on.
    @Test func aHeadingIsNeverLeftAtTheFootOfAPage() async throws {
        let lines = Fixtures.words(38).joined(separator: "\n")
        var pagesOfHeadings: [Set<Int>] = [[], [], []]
        for height in 10...90 {
            let spacer = try Fixtures.photo(width: 20, height: height)
            let cheese = SharedCheese(
                name: "Brie",
                image: spacer,
                about: lines,
                attributes: [SharedAttribute(label: "Milk", values: ["Cow"])],
                tastings: [
                    SharedTasting(date: "1 May", notes: lines, photos: [spacer]),
                    SharedTasting(date: "2 May", rating: "★", photos: [spacer]),
                ]
            )
            let recipe = SharedRecipe(
                name: "Tart",
                image: spacer,
                ingredients: Fixtures.words(35).joined(separator: "\n"),
                steps: "Bake.\nEat."
            )
            let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
            let printedRecipe = try PrintedDocument(await Fixtures.renderer().pdf(of: recipe))

            let attributes = try pageIndex(of: "Attributes", in: printed)
            #expect(printed.lines(ofPage: attributes).contains("Milk Cow"), "\(height)")
            let tasting = try pageIndex(of: "2 May", in: printed)
            #expect(printed.lines(ofPage: tasting).contains("★"), "\(height)")
            #expect(printed.images.last?.page == tasting, "\(height)")
            let steps = try pageIndex(of: "Steps", in: printedRecipe)
            let stepsLines = printedRecipe.lines(ofPage: steps)
            #expect(stepsLines.contains("Bake.") && stepsLines.contains("Eat."), "\(height)")
            for (index, page) in [attributes, tasting, steps].enumerated() {
                pagesOfHeadings[index].insert(page)
            }
        }
        // Each heading has to have crossed the foot of a page for this to have tested it.
        #expect(pagesOfHeadings.map(\.count) == [2, 2, 2])
    }

    // MARK: Scripts

    @Test func latinGreekCyrillicJapaneseAndEmojiCanBeReadAndSearched() async throws {
        let texts = [
            "Époisses, œuf, fi ffi", "Ελληνική φέτα", "Российский сыр", "日本語のチーズ、雪印",
            "🧀",
        ]
        let cheese = SharedCheese(
            name: "Époisses 日本 チーズ",
            about: texts.joined(separator: "\n"),
            tags: ["日本", "сыр"]
        )
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        let lines = printed.lines(ofPage: 0)
        #expect(lines.first == "Époisses 日本 チーズ")
        for text in texts {
            #expect(lines.contains(text), "\(text)")
            #expect(!printed.document.findString(text, withOptions: .literal).isEmpty, "\(text)")
        }
        // PDFKit puts no space between a word and a Japanese one.
        #expect(lines.contains("Tags日本 сыр"))
    }

    /// The system's own fonts for these look right, but a PDF does not give them back. The
    /// document fonts do for Arabic and Thai, but not for every word in Hindi: one with a
    /// short i is a limit that `docs/design.md` names.
    @Test func arabicThaiAndHindiWithoutAShortICanBeReadAndSearched() async throws {
        let texts = ["جبنة فرنسية من حليب البقر", "ก๋วยเตี๋ยวชีส", "पनीर का टुकड़ा"]
        for text in texts {
            // The Japanese paragraph has to be left as it is.
            let cheese = SharedCheese(name: text, about: text + "\n日本語のチーズ、雪印", tags: [text])
            let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
            let lines = printed.lines(ofPage: 0)
            #expect(lines.first == text)
            #expect(lines.contains(text))
            #expect(lines.contains("日本語のチーズ、雪印"), "\(lines)")
            // The name, the description, the tag and the footer.
            #expect(printed.document.findString(text, withOptions: []).count == 4, "\(text)")
        }
    }

    @Test func emptyLinesAreKeptAroundJapanese() async throws {
        let paragraphs = ["Pressed", "Cooked", "日本語のチーズ", "Aged", "Firm"]
        let cheese = SharedCheese(name: "", about: paragraphs.joined(separator: "\n\n"))
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        let tops = try paragraphs.map { try printed.area(of: $0, onPage: 0).maxY }
        for (upper, lower) in zip(tops, tops.dropFirst()) {
            // Two lines of text of 11 points.
            #expect(upper - lower > 22, "\(tops)")
        }
    }

    /// Core Text sets a very long text in a simpler way, in which these fall apart.
    @Test func joinedLettersAndEmojiStayJoinedInALongText() async throws {
        let joined = "👩🏽‍🌾 العربية 👩🏽‍🌾"
        let filler = Fixtures.words(3_000).joined(separator: " ")
        var firstLines: [CGRect] = []
        for about in [joined, joined + "\n" + filler] {
            let cheese = SharedCheese(name: "", about: about)
            let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
            // The first line is the heading.
            firstLines.append(try #require(printed.lineAreas(ofPage: 0).dropFirst().first))
        }
        #expect(abs(firstLines[0].width - firstLines[1].width) < 0.5, "\(firstLines)")
    }

    /// Without the mark, an English system sets these in a font for Simplified Chinese.
    @Test func japaneseIsSetInAJapaneseFont() async throws {
        let japanese = SharedCheese(name: "", about: "骨を直す")
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: japanese))
        let names = try printed.fontNames(ofPage: 0)
        #expect(!names.isEmpty)
        #expect(!names.contains { $0.contains("SC-") }, "\(names)")
    }

    @Test func aThemeWithItsOwnFontsIsPrintedInThem() async throws {
        let fonts = Theme.Fonts(
            title: Fixtures.themeWithItsOwnFonts.fonts.titleDescription,
            heading: Fixtures.themeWithItsOwnFonts.fonts.headingDescription,
            body: Fixtures.themeWithItsOwnFonts.fonts.bodyDescription,
            bodyStrong: Fixtures.themeWithItsOwnFonts.fonts.bodyStrongDescription,
            caption: ThemeFont(.caption, family: "No Such Family")
        )
        let cheese = SharedCheese(name: "Edam", about: "Text.")
        let printed = try PrintedDocument(
            await Fixtures.renderer(theme: Fixtures.theme(fonts: fonts)).pdf(of: cheese)
        )
        let names = try printed.fontNames(ofPage: 0)
        for name in ["Georgia-Bold", "AvenirNext-DemiBold", "Georgia"] {
            #expect(names.contains(name), "\(names)")
        }
        // The footer, in the system font, and nothing in Core Text's own stand-in.
        #expect(names.contains { $0.contains("SF") }, "\(names)")
        #expect(!names.contains { $0.contains("Helvetica") }, "\(names)")
    }

    // MARK: Photos

    @Test(arguments: Theme.all.map(\.id))
    func everyPhotoIsPrintedInItsProportions(themeIdentifier: String) async throws {
        let theme = try #require(Theme.all.first { $0.id == themeIdentifier })
        let sizes = [(4000, 3000), (900, 2700), (3000, 300), (30, 20), (200, 200)]
        var photos = try sizes.map { width, height in
            try Fixtures.photo(width: width, height: height)
        }
        photos += try Fixtures.photos(55) { "Caption \($0)" }
        let cheese = SharedCheese(
            name: "Edam",
            image: photos[0],
            map: photos[1],
            photos: photos
        )
        let printed = try PrintedDocument(
            await Fixtures.renderer(theme: theme).pdf(of: cheese)
        )

        #expect(printed.images.count == 62)
        #expect(printed.images.suffix(55).map(\.pixels.width) == (0..<55).map { CGFloat(40 + $0) })
        let expected = [sizes[0], sizes[1]] + sizes
        for (image, size) in zip(printed.images, expected) {
            let proportions = CGFloat(size.0) / CGFloat(size.1)
            #expect(abs(image.area.width / image.area.height / proportions - 1) < 0.02)
        }
        let body = CGRect(origin: .zero, size: PaperSize.letter.size)
            .insetBy(dx: PageLayout.margin, dy: PageLayout.margin)
        for image in printed.images {
            #expect(body.insetBy(dx: -0.01, dy: -0.01).contains(image.area))
            let resolution = image.pixels.width / image.area.width * 72
            #expect(resolution < PageLayout.photoResolution * 1.1)
        }
        for (index, image) in printed.images.enumerated() {
            let others = printed.images[(index + 1)...].filter { $0.page == image.page }
            #expect(!others.contains { $0.area.intersects(image.area) })
        }
    }

    @Test func aPhotoIsTurnedUprightAndLosesItsMetadata() async throws {
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 46.7, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 5.9, kCGImagePropertyGPSLongitudeRef: "E",
            ],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "Pocket camera"],
        ]
        let data = try Fixtures.image(
            width: 120,
            height: 80,
            type: .jpeg,
            properties: properties
        )
        #expect(try imageProperties(of: data)[kCGImagePropertyGPSDictionary] != nil)

        let cheese = SharedCheese(name: "Edam", photos: [SharedPhoto { data }])
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        let image = try #require(printed.images.first)
        #expect(image.pixels == CGSize(width: 80, height: 120))
        #expect(abs(image.area.width / image.area.height - 80 / 120) < 0.01, "\(image.area)")
        let kept = try imageProperties(of: image.data)
        #expect(kept[kCGImagePropertyGPSDictionary] == nil)
        let camera = kept[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        #expect(camera?[kCGImagePropertyTIFFModel] == nil)
    }

    @Test(arguments: [(PaperColor.theme, [0xFB, 0xF6, 0xE9]), (.white, [0xFF, 0xFF, 0xFF])])
    func thePageAndASeeThroughPhotoShowThePaper(
        paperColor: PaperColor,
        color: [UInt8]
    ) async throws {
        let clear = try Fixtures.photo(width: 200, height: 200, opacity: 0)
        let printed = try PrintedDocument(
            await Fixtures.renderer(paperColor: paperColor)
                .pdf(of: SharedCheese(name: "", image: clear))
        )
        let photo = try #require(printed.images.first).area
        for point in [CGPoint(x: 1, y: 1), CGPoint(x: photo.midX, y: photo.midY)] {
            let shown = try printed.color(ofPage: 0, at: point)
            for (channel, expected) in zip(shown, color) {
                #expect(abs(Int(channel) - Int(expected)) <= 2, "\(point): \(shown)")
            }
        }
    }

    // MARK: Metadata

    @Test func theFileNamesThePageAndNothingElse() async throws {
        let name = "Comté (24 months) /Producer (x) 日本"
        let printed = try PrintedDocument(
            await Fixtures.renderer().pdf(of: SharedCheese(name: name, about: "Text."))
        )
        let attributes = try #require(printed.document.documentAttributes)
        #expect(attributes[PDFDocumentAttribute.titleAttribute] as? String == name)
        let producer = attributes[PDFDocumentAttribute.producerAttribute] as? String ?? ""
        #expect(producer.trimmingCharacters(in: .whitespaces) == "")
        #expect(attributes[PDFDocumentAttribute.authorAttribute] == nil)
        #expect(attributes[PDFDocumentAttribute.creatorAttribute] == nil)
        for text in ["Version", "Quartz", "Build", NSUserName()] {
            #expect(printed.data.range(of: Data(text.utf8)) == nil, "\(text)")
        }
    }

    /// Quartz breaks the line that holds the title and the signature, and where depends on
    /// how long the title is.
    @Test func noTitleKeepsTheSignature() async throws {
        let names =
            (1...120).flatMap { count in
                ["a", "é"].map { String(repeating: $0, count: count) }
            } + ["Gruyère AOP", "Comté vieux", "Bûche Noire", "/Producer", "/Producer ("]
        for name in names {
            let printed = try PrintedDocument(
                await Fixtures.renderer().pdf(of: SharedCheese(name: name))
            )
            let attributes = printed.document.documentAttributes
            #expect(attributes?[PDFDocumentAttribute.titleAttribute] as? String == name)
            let producer = attributes?[PDFDocumentAttribute.producerAttribute] as? String ?? ""
            #expect(producer.allSatisfy { $0 == " " }, "\(name.count): \(producer)")
            #expect(printed.data.range(of: Data("Quartz".utf8)) == nil, "\(name.count)")
        }
    }

    @Test func aFileWithoutASignatureIsLeftAsItIs() {
        let file = Data("%PDF-1.3 /Producer <6D61634F53> /Title (Comté)".utf8)
        #expect(PageDocument.withoutProducer(file) == file)
    }

    // MARK: Helpers

    private func pageIndex(of line: String, in printed: PrintedDocument) throws -> Int {
        try #require(
            (0..<printed.pageCount).first { printed.lines(ofPage: $0).contains(line) }
        )
    }

    private func expectTextInsideTheMargins(of printed: PrintedDocument) throws {
        for index in 0..<printed.pageCount {
            let page = try #require(printed.document.page(at: index))
            // Three points for the parts of letters that hang below the last line.
            let body = page.bounds(for: .mediaBox)
                .insetBy(dx: PageLayout.margin - 1, dy: PageLayout.margin - 3)
            for area in try printed.lineAreas(ofPage: index) {
                #expect(body.contains(area), "page \(index + 1): \(area)")
            }
        }
    }

    private func imageProperties(of data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
        return try #require(properties as? [CFString: Any])
    }
}
