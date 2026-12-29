import CoreGraphics
import CoreText
import Foundation
import Testing

@testable import CheeseWizCore

/// Where things land beside and under one another.
@Suite(.timeLimit(.minutes(1)))
struct PageFlowTests {
    private typealias Fixtures = SharingFixtures

    /// A taller line further on, or a taller label, must not move the two apart.
    @Test(arguments: [
        "Pressed.", "Pressed.\nTurned 🧀", "Pressed.\nก๋วยเตี๋ยว ཧཱུྃ", "🧀\nPressed.",
    ], [PaperStyle.TextRole.caption, .title])
    func aLabelStandsOnTheFirstLineOfItsText(
        text: String,
        labelRole: PaperStyle.TextRole
    ) async throws {
        let style = await PaperStyle(.notebook, paperColor: .theme)
        let label = try #require(StyledText("4 Oct", as: labelRole, in: style))

        var textFlow = PageFlow(PageLayout(.letter))
        try textFlow.addRow(label, StyledText(text, as: .body, in: style))
        let rows = textFlow.pages[0].compactMap(baseline)
        try #require(rows.count == 2)
        #expect(abs(rows[0] - rows[1]) < 0.01, "\(rows)")

        // The second is too long for a chip and the third has a line break, so both are set
        // as paragraphs.
        for value in ["Cow", String(repeating: "Cow milk. ", count: 9), "Cow\nand goat"] {
            var chipFlow = PageFlow(PageLayout(.letter))
            let chip = try #require(StyledText(value, as: .chip, in: style))
            try chipFlow.addRow(label, chips: [chip])
            let chipRows = chipFlow.pages[0].compactMap(baseline)
            try #require(chipRows.count == 2)
            #expect(abs(chipRows[0] - chipRows[1]) < 0.01, "\(value): \(chipRows)")
        }
    }

    /// Moves a row down the page a tenth of a point at a time, past the foot and on.
    @Test(arguments: [Theme.notebook.id, "own fonts"])
    func aLabelIsOnThePageOfItsText(themeIdentifier: String) async throws {
        let theme =
            Theme.all.first { $0.id == themeIdentifier } ?? Fixtures.themeWithItsOwnFonts
        let style = await PaperStyle(theme, paperColor: .theme)
        for label in ["4 Oct 2026", "٤ أكتوبر", "๔ ตุลาคม ปี่", "Milk 🐄", "နို့"] {
            let label = try #require(StyledText(label, as: .caption, in: style))
            for text in ["Pressed.", "Pressed.\nTurned.", "เนื้อ"] {
                let body = try #require(StyledText(text, as: .body, in: style))
                let chip = try #require(StyledText(text, as: .chip, in: style))
                var pages = Set<Int>()
                for tenth in 0..<450 {
                    var empty = PageFlow(PageLayout(.letter))
                    let height = empty.layout.bodyHeight - 45 + CGFloat(tenth) / 10
                    try fill(&empty, downTo: height, in: style)
                    var withText = empty
                    try withText.addRow(label, body)
                    var withChip = empty
                    try withChip.addRow(label, chips: [chip])
                    for flow in [withText, withChip] {
                        let rows = flow.pages.map { $0.compactMap(baseline).count }
                        #expect(rows.filter { $0 > 0 } == [2], "\(text) at \(tenth): \(rows)")
                        pages.formUnion(rows.indices.filter { rows[$0] > 0 })
                    }
                }
                // It has to have crossed the foot of the page for this to have tested it.
                #expect(pages == [0, 1])
            }
        }
    }

    /// Moves a heading and a photo down the page, with a caption that fits under the photo
    /// and with one that no page can hold.
    @Test(arguments: [2, 90])
    func aPhotoIsOnThePageOfItsHeadingAndItsCredit(captionLines: Int) async throws {
        let style = await PaperStyle(.notebook, paperColor: .theme)
        let caption = (1...captionLines).map { "Rind \($0)" }.joined(separator: "\n")
        let cell = PageFlow.PhotoCell(
            photo: PagePhoto(missing: "", fitting: CGSize(width: 200, height: 150), in: style),
            credit: StyledText("Ada, CC BY 4.0", as: .caption, in: style),
            caption: StyledText(caption, as: .caption, in: style)
        )
        var pages = Set<Int>()
        for lines in 1...50 {
            var flow = PageFlow(PageLayout(.letter))
            let above = Fixtures.words(lines).joined(separator: "\n")
            try flow.add(StyledText(above, as: .body, in: style))
            flow.hold(StyledText("Photos", as: .heading, in: style), gap: 20, hasRule: true)
            try flow.addPhotos([cell], in: [flow.layout.body])

            let page = try #require(flow.pages.firstIndex { photoArea(on: $0) != nil })
            let photo = try #require(photoArea(on: flow.pages[page]))
            #expect(photo.minY >= flow.layout.paper.height - flow.layout.bodyBottom)
            let document = PageDocument(
                style: style, layout: flow.layout, title: "", footer: "",
                pageNumber: { "\($0) of \($1)" }
            )
            let printed = try PrintedDocument(document.pdf(of: flow.pages))
            let text = printed.lines(ofPage: page)
            #expect(text.contains("Photos"), "\(lines) lines: \(text)")
            #expect(text.contains("Ada, CC BY 4.0"), "\(lines) lines: \(text)")
            if captionLines == 2 { #expect(text.contains("Rind 2"), "\(lines) lines: \(text)") }
            // Nothing is moved that has room.
            if lines < 20 { #expect(page == 0, "\(lines) lines") }
            pages.insert(page)
        }
        #expect(pages == [0, 1])
    }

    @Test func aPhotoUnderAHeadingThatFillsThePageGoesToTheNext() async throws {
        let style = await PaperStyle(.notebook, paperColor: .theme)
        let photo = PagePhoto(missing: "", fitting: CGSize(width: 400, height: 300), in: style)
        var flow = PageFlow(PageLayout(.letter))
        let heading = Fixtures.words(30).joined(separator: "\n")
        flow.hold(StyledText(heading, as: .heading, in: style), gap: 0)
        try flow.addPhotos(
            [PageFlow.PhotoCell(photo: photo, credit: nil, caption: nil)],
            in: [flow.layout.body]
        )
        #expect(flow.pages.map { photoArea(on: $0) != nil } == [false, true])
    }

    /// Moves a row of two photos past the foot of the page. The first has a caption that no
    /// page can hold, and the second a short one.
    @Test func aShortCaptionStaysWithItsPhotoBesideALongOne() async throws {
        let style = await PaperStyle(.notebook, paperColor: .theme)
        let long = Fixtures.words(300).joined(separator: " ")
        let cells = [long, "Rind"].map { caption in
            PageFlow.PhotoCell(
                photo: PagePhoto(missing: "", fitting: CGSize(width: 160, height: 160), in: style),
                credit: StyledText("Ada, CC BY 4.0", as: .caption, in: style),
                caption: StyledText(caption, as: .caption, in: style)
            )
        }
        var pages = Set<Int>()
        for half in 0..<120 {
            var flow = PageFlow(PageLayout(.letter))
            let columns = flow.layout.body.divided(into: 2)
            try fill(&flow, downTo: flow.layout.bodyHeight - 180 + CGFloat(half) / 2, in: style)
            try flow.addPhotos(cells, in: columns)
            let textsOnEachPage = flow.pages.map { marks in
                marks.compactMap(textArea).count { $0.minX == columns[1].left }
            }
            #expect(textsOnEachPage.filter { $0 > 0 } == [2], "\(half): \(textsOnEachPage)")
            pages.formUnion(textsOnEachPage.indices.filter { textsOnEachPage[$0] > 0 })
        }
        #expect(pages == [0, 1])
    }

    /// Captions of more and more lines, up to and past the last that a new page can hold.
    @Test(arguments: [nil, "Photos"])
    func aCaptionIsNotPartedThatFitsOnANewPage(heading: String?) async throws {
        let style = await PaperStyle(.notebook, paperColor: .theme)
        let above = StyledText(Fixtures.words(20).joined(separator: "\n"), as: .body, in: style)
        var whole = Set<Bool>()
        for lines in 20...60 {
            let caption = Array(repeating: "Rind", count: lines).joined(separator: "\n")
            let cell = PageFlow.PhotoCell(
                photo: PagePhoto(missing: "", fitting: CGSize(width: 160, height: 160), in: style),
                credit: StyledText("Ada, CC BY 4.0", as: .caption, in: style),
                caption: StyledText(caption, as: .caption, in: style)
            )
            func pagesOfTheCell(under text: StyledText?) throws -> [[PageMark]] {
                var flow = PageFlow(PageLayout(.letter))
                try flow.add(text)
                let heading = StyledText(heading ?? "", as: .heading, in: style)
                flow.hold(heading, gap: 20, hasRule: true)
                try flow.addPhotos([cell], in: [flow.layout.body])
                return Array(flow.pages.drop { photoArea(on: $0) == nil })
            }
            let fits = try pagesOfTheCell(under: nil).count == 1
            whole.insert(fits)
            let pages = try pagesOfTheCell(under: above)
            #expect((pages.count == 1) == fits, "\(lines) lines")
            #expect(try #require(pages.first).contains(where: isRule) == (heading != nil))
        }
        #expect(whole == [true, false])
    }

    /// As for an entry that is only a name.
    @Test func aHeadingWithNothingUnderItStaysWhole() async throws {
        let style = await PaperStyle(.notebook, paperColor: .theme)
        let heading = StyledText("Tart with\nRaclette", as: .heading, in: style)
        var pages = Set<Int>()
        for half in 0..<160 {
            var flow = PageFlow(PageLayout(.letter))
            try fill(&flow, downTo: flow.layout.bodyHeight - 80 + CGFloat(half) / 2, in: style)
            flow.hold(heading, gap: 10, hasRule: true)
            try flow.releaseHeadings()
            let page = try #require(flow.pages.firstIndex { $0.contains(where: isRule) })
            #expect(flow.pages.map { $0.compactMap(textArea).count }.filter { $0 > 0 } == [1])
            for case .rule(let area) in flow.pages[page] {
                #expect(area.minY >= flow.layout.paper.height - flow.layout.bodyBottom, "\(half)")
            }
            pages.insert(page)
        }
        #expect(pages == [0, 1])
    }

    /// Arabic is written from the right, but the page it is on begins at the left.
    @Test func everyLineStartsAtTheLeft() async throws {
        let style = await PaperStyle(.notebook, paperColor: .theme)
        for role in PaperStyle.TextRole.allCases {
            for text in ["٤ أكتوبر ٢٠٢٦", "جبنة فرنسية من حليب البقر\nطازج", "Cow\n日本\nעז"] {
                var flow = PageFlow(PageLayout(.letter))
                try flow.add(StyledText(text, as: role, in: style))
                guard case .text(let frame) = try #require(flow.pages[0].first) else {
                    Issue.record("\(text) is not set as text")
                    continue
                }
                let lines = CFArrayGetCount(CTFrameGetLines(frame))
                var origins = [CGPoint](repeating: .zero, count: lines)
                CTFrameGetLineOrigins(frame, CFRange(), &origins)
                #expect(lines == text.split(separator: "\n").count)
                #expect(origins.allSatisfy { abs($0.x) < 0.01 }, "\(role) \(text): \(origins)")
            }
        }
    }

    private func photoArea(on marks: [PageMark]) -> CGRect? {
        marks.compactMap { if case .missingPhoto(let area) = $0 { area } else { nil } }.first
    }

    private func textArea(of mark: PageMark) -> CGRect? {
        if case .text(let frame) = mark { CTFrameGetPath(frame).boundingBox } else { nil }
    }

    private func isRule(_ mark: PageMark) -> Bool {
        if case .rule = mark { true } else { false }
    }

    @Test func chipsOnTheNextPageStartAtTheEdgeOfTheirColumn() async throws {
        let style = await PaperStyle(.notebook, paperColor: .theme)
        let chips = Fixtures.words(600).compactMap { StyledText($0, as: .chip, in: style) }
        var flow = PageFlow(PageLayout(.letter))
        try flow.addRow(nil, chips: chips)
        #expect(flow.pages.count > 2)
        for marks in flow.pages {
            let areas = marks.compactMap { mark -> CGRect? in
                if case .chip(let area) = mark { area } else { nil }
            }
            let first = try #require(areas.first)
            #expect(first.minX == flow.layout.values.left)
            #expect(first.maxY == flow.layout.paper.height - flow.layout.bodyTop)
        }
    }

    /// The low chip still has room at the foot of the page, and the tall one beside it has
    /// not.
    @Test func aTallChipThatHasNoRoomBesideALowOneStartsAtTheEdgeToo() async throws {
        let style = await PaperStyle(.notebook, paperColor: .theme)
        let low = try #require(StyledText("Cow", as: .chip, in: style))
        let tall = try #require(StyledText("ཧཱུྃ", as: .chip, in: style))
        var parted = 0
        for tenth in 0..<450 {
            var flow = PageFlow(PageLayout(.letter))
            try fill(&flow, downTo: flow.layout.bodyHeight - 45 + CGFloat(tenth) / 10, in: style)
            try flow.addRow(nil, chips: [low, tall])
            let chips = flow.pages.map { marks in
                marks.compactMap { if case .chip(let area) = $0 { area } else { nil } }
            }
            guard chips.map(\.count) == [1, 1] else { continue }
            parted += 1
            #expect(chips[1][0].minX == flow.layout.values.left)
        }
        #expect(parted > 0)
    }

    /// Leaves a page empty but for the photos that take up its upper part.
    private func fill(
        _ flow: inout PageFlow,
        downTo height: CGFloat,
        in style: PaperStyle
    ) throws {
        // Two, because a photo is as wide as it is high and a page is higher than wide.
        for height in [370, height - 370 - 2 * PageLayout.blockGap] {
            let box = CGSize(width: 500, height: height)
            let photo = PagePhoto(missing: "", fitting: box, in: style)
            let cell = PageFlow.PhotoCell(photo: photo, credit: nil, caption: nil)
            try flow.addPhotos([cell], in: [flow.layout.body])
        }
    }

    private func baseline(of mark: PageMark) -> CGFloat? {
        switch mark {
        case .text(let frame):
            var origin = CGPoint.zero
            CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 1), &origin)
            return CTFrameGetPath(frame).boundingBox.minY + origin.y
        case .line(_, let start): return start.y
        default: return nil
        }
    }

    @Test func aLongLabelKeepsClearOfItsValueAndOfTheNextRow() async throws {
        let words = Fixtures.words(12)
        let cheese = SharedCheese(
            name: "Edam",
            attributes: [
                SharedAttribute(label: words.joined(separator: " "), values: ["Firm"]),
                SharedAttribute(label: "Milk", values: ["Cow"]),
            ]
        )
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        let value = try printed.area(of: "Firm", onPage: 0)
        let next = try printed.area(of: "Milk", onPage: 0)
        let label = try words.map { try printed.area(of: $0, onPage: 0) }
        #expect(Set(label.map(\.minY)).count > 3)
        for area in label {
            #expect(area.maxX < value.minX, "\(area)")
            #expect(area.minY >= next.maxY, "\(area)")
        }
    }

    @Test func aTagKeepsItsLineBreak() async throws {
        let cheese = SharedCheese(name: "Edam", tags: ["from the\nmarket", "again"])
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        #expect(
            printed.lines(ofPage: 0) == ["Edam", "Tags from the", "market", "again", "Edam 1 of 1"]
        )
    }

    /// An entry that is only a name is still finished before the next begins. Otherwise
    /// the names wait for one another, and all of them leave the page together.
    @Test func entriesWithOnlyANameFillThePage() async throws {
        let notes = Fixtures.words(30).joined(separator: "\n")
        let names = (1...20).map { "Entry \($0)" }
        let cheese = SharedCheese(
            name: "Edam",
            recipes: [SharedRecipe(name: "Tart", steps: notes)]
                + names.map { SharedRecipe(name: $0) },
            tastings: [SharedTasting(date: "1 May", notes: notes)]
                + names.map { SharedTasting(date: $0) },
            batches: [SharedBatch(name: "Batch", verdict: SharedVerdict(notes: notes))]
                + names.map { SharedBatch(name: $0) }
        )
        let printed = try PrintedDocument(await Fixtures.renderer().pdf(of: cheese))
        for section in ["Recipes", "Tastings", "Makes"] {
            let first = try #require(
                (0..<printed.pageCount).first { printed.lines(ofPage: $0).first == section }
            )
            #expect(printed.lines(ofPage: first).contains(names[0]), "\(section)")
            #expect(!printed.lines(ofPage: first).contains(names[19]), "\(section)")
        }
    }
}
