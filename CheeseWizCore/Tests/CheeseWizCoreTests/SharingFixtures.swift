import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import CheeseWizCore

enum SharingFixtures {
    static let labels = SharedLabels(
        description: "Description",
        attributes: "Attributes",
        tags: "Tags",
        recipes: "Recipes",
        tastings: "Tastings",
        makes: "Makes",
        photos: "Photos",
        cheeses: "Cheeses",
        ingredients: "Ingredients",
        steps: "Steps",
        bought: "Bought",
        madeOn: "Made on",
        recipe: "Recipe",
        milkSource: "Milk source",
        aging: "Aging",
        journal: "Journal",
        verdict: "Verdict",
        opened: "Opened",
        missingPhoto: "Photo missing",
        pageNumber: { "\($0) of \($1)" }
    )

    static func renderer(
        theme: Theme = .notebook,
        paperSize: PaperSize = .letter,
        paperColor: PaperColor = .theme,
        labels: SharedLabels = labels
    ) -> PageRenderer {
        PageRenderer(theme: theme, paperSize: paperSize, paperColor: paperColor, labels: labels)
    }

    /// With a tall serif for texts and a low sans serif for labels. Both fonts come with
    /// every Mac and iPhone.
    static let themeWithItsOwnFonts = theme(
        fonts: Theme.Fonts(
            title: ThemeFont(.largeTitle, family: "Georgia", weight: .bold),
            heading: ThemeFont(.title3, family: "Avenir Next", weight: .semibold),
            body: ThemeFont(.body, family: "Georgia"),
            bodyStrong: ThemeFont(.body, family: "Georgia", weight: .bold),
            caption: ThemeFont(.caption, family: "Avenir Next")
        )
    )

    /// The notebook with other fonts, as a new theme would have them.
    static func theme(fonts: Theme.Fonts) -> Theme {
        Theme(
            id: "test", name: Theme.notebook.name, colors: Theme.notebook.colors, fonts: fonts,
            shapes: Theme.notebook.shapes
        )
    }

    /// Words that are all different, so that one lost, doubled or out of place shows.
    static func words(_ count: Int) -> [String] {
        (0..<count).map { "w" + String(10_000 + $0) }
    }

    /// The fixture words in a text, in the order they are read.
    static func words(in text: String) -> [String] {
        text.matches(of: /w\d{5}/).map { String($0.output) }
    }

    static func bitmap(width: Int, height: Int) throws -> CGContext {
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        return try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
    }

    /// A picture of one color, stored the way a camera does when `properties` say so.
    static func image(
        width: Int,
        height: Int,
        type: UTType = .png,
        opacity: CGFloat = 1,
        properties: [CFString: Any] = [:]
    ) throws -> Data {
        let context = try bitmap(width: width, height: height)
        context.setFillColor(red: 0.8, green: 0.2, blue: 0.1, alpha: opacity)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)
        )
        let image = try #require(context.makeImage())
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        try #require(CGImageDestinationFinalize(destination))
        return data as Data
    }

    static func photo(
        width: Int = 60,
        height: Int = 40,
        opacity: CGFloat = 1,
        caption: String = "",
        credit: String = ""
    ) throws -> SharedPhoto {
        let data = try image(width: width, height: height, opacity: opacity)
        return SharedPhoto(caption: caption, credit: credit) { data }
    }

    /// Photos too small to be reduced, each of a width of its own.
    static func photos(
        _ count: Int,
        caption: (Int) -> String = { _ in "" }
    ) throws -> [SharedPhoto] {
        try (0..<count).map { index in
            try photo(width: 40 + index, height: 60, caption: caption(index))
        }
    }

    static let recipe = SharedRecipe(
        name: "Fondue",
        kind: "Dish",
        cheeses: ["Comté", "Gruyère"],
        ingredients: "300 g Comté\n1 clove garlic",
        steps: "Rub the pot.\nMelt the cheese."
    )

    static let batch = SharedBatch(
        name: "Batch of 3 Oct 2026",
        madeOn: "3 Oct 2026",
        recipe: "Alpine tomme",
        milkSource: "Raw cow, local dairy",
        aging: "78 days",
        journal: [
            SharedJournalEntry(date: "4 Oct 2026", text: "Pressed overnight."),
            SharedJournalEntry(date: "5 Oct 2026", text: "Out of the brine."),
            SharedJournalEntry(date: "6 Oct 2026"),
        ],
        verdict: SharedVerdict(
            openedOn: "20 Dec 2026",
            rating: "★★★★☆",
            notes: "Supple, a little sharp."
        )
    )

    static let tasting = SharedTasting(
        date: "14 Dec 2026",
        rating: "★★★★★",
        bought: "Saturday market",
        notes: "Brown butter, crystals."
    )
}
