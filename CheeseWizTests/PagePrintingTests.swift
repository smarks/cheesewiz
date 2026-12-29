import CheeseWizCore
import Foundation
import PDFKit
import Testing

/// `CheeseWizCore`'s own tests run on a Mac only. This prints a page inside the app, so on
/// an iPhone too, where fonts, colors and the PDF's signature come from another system.
struct PagePrintingTests {
    private static let labels = SharedLabels(
        description: "Description", attributes: "Attributes", tags: "Tags",
        recipes: "Recipes", tastings: "Tastings", makes: "Makes", photos: "Photos",
        cheeses: "Cheeses", ingredients: "Ingredients", steps: "Steps", bought: "Bought",
        madeOn: "Made on", recipe: "Recipe", milkSource: "Milk source", aging: "Aging",
        journal: "Journal", verdict: "Verdict", opened: "Opened",
        missingPhoto: "Photo missing", pageNumber: { "\($0) of \($1)" }
    )

    @Test(.timeLimit(.minutes(1)), arguments: Theme.all.map(\.id))
    @MainActor func aPageIsPrintedOnThisPlatform(themeIdentifier: String) async throws {
        let theme = try #require(Theme.all.first { $0.id == themeIdentifier })
        let about = ["日本語のチーズ 🧀", "جبنة فرنسية", "ก๋วยเตี๋ยวชีส", "पनीर का टुकड़ा"]
        let cheese = SharedCheese(
            name: "Comté",
            about: about.joined(separator: "\n"),
            tags: ["сыр"]
        )
        let renderer = PageRenderer(
            theme: theme, paperSize: .a4, paperColor: .theme, labels: Self.labels
        )
        let data = try await renderer.pdf(of: cheese)

        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount == 1)
        let lines = try #require(document.page(at: 0)?.string?.split(separator: "\n"))
        #expect(
            lines.map(String.init)
                == ["Comté", "Description"] + about + ["Tags сыр", "Comté 1 of 1"]
        )

        // The system signs a PDF with its version and build, which are nobody's business.
        for trace in ["Quartz", "OS Version", "Build"] {
            #expect(data.range(of: Data(trace.utf8)) == nil, "\(trace)")
        }
        let attributes = document.documentAttributes
        let producer = attributes?[PDFDocumentAttribute.producerAttribute] as? String ?? ""
        #expect(producer.trimmingCharacters(in: .whitespaces).isEmpty, "\(producer)")
    }

    /// The signature is after the title, and where the system breaks the line depends on how
    /// long both are. The signature is longer on a Mac than on an iPhone.
    @Test(.timeLimit(.minutes(1)))
    @MainActor func noTitleKeepsTheSignature() async throws {
        let theme = try #require(Theme.all.first)
        let renderer = PageRenderer(
            theme: theme, paperSize: .a4, paperColor: .theme, labels: Self.labels
        )
        for count in 1...120 {
            for letter in ["a", "é"] {
                let name = String(repeating: letter, count: count)
                let data = try await renderer.pdf(of: SharedCheese(name: name))
                let title = PDFDocument(data: data)?
                    .documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String
                #expect(title == name)
                #expect(data.range(of: Data("Quartz".utf8)) == nil, "\(count) \(letter)")
            }
        }
    }
}
