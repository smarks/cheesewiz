import CoreGraphics
import CoreText
import Foundation

public enum SharingError: Error, Equatable {
    case textDoesNotFit
    case outOfMemory
}

/// Makes the PDF of a cheese's page, of a recipe or of a batch. Cancelling the task stops
/// the work before the next page or photo.
public struct PageRenderer: Sendable {
    private let theme: Theme
    private let paperSize: PaperSize
    private let paperColor: PaperColor
    private let labels: SharedLabels

    public init(
        theme: Theme,
        paperSize: PaperSize,
        paperColor: PaperColor,
        labels: SharedLabels
    ) {
        self.theme = theme
        self.paperSize = paperSize
        self.paperColor = paperColor
        self.labels = labels
    }

    // `@concurrent`, because reducing sixty photos would hold up the main thread.

    @concurrent public func pdf(of cheese: SharedCheese) async throws -> Data {
        try await pdf(title: cheese.name, footer: cheese.name) { try await $0.add(cheese) }
    }

    @concurrent public func pdf(of recipe: SharedRecipe) async throws -> Data {
        try await pdf(title: recipe.name, footer: recipe.name) {
            try await $0.add(recipe, as: .document)
        }
    }

    /// - Parameter cheese: The name of the cheese that the batch is of.
    @concurrent public func pdf(of batch: SharedBatch, cheese: String) async throws -> Data {
        try await pdf(title: batch.name, footer: cheese) {
            try await $0.add(batch, of: cheese, as: .document)
        }
    }

    private func pdf(
        title: String,
        footer: String,
        compose: (inout PageComposer) async throws -> Void
    ) async throws -> Data {
        let style = await PaperStyle(theme, paperColor: paperColor)
        let layout = PageLayout(paperSize)
        var composer = PageComposer(style: style, labels: labels, flow: PageFlow(layout))
        try await compose(&composer)
        try composer.flow.releaseHeadings()
        let document = PageDocument(
            style: style, layout: layout, title: title, footer: footer,
            pageNumber: labels.pageNumber
        )
        return try document.pdf(of: composer.flow.pages)
    }
}
