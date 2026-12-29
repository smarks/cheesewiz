import CoreGraphics
import Foundation
import os

/// Decides what each kind of page holds, and in which order.
struct PageComposer {
    /// A recipe or a batch is a document of its own, or one entry on a cheese's page.
    enum Standing {
        case document, entry

        var nameRole: PaperStyle.TextRole { self == .document ? .title : .heading }
        var partRole: PaperStyle.TextRole { self == .document ? .heading : .subheading }
    }

    let style: PaperStyle
    let labels: SharedLabels
    var flow: PageFlow

    // MARK: Pages

    mutating func add(_ cheese: SharedCheese) async throws {
        flow.hold(text(cheese.name, .title), gap: 0)
        try await addPictures([cheese.image, cheese.map])
        try await addPart(labels.description, .heading) { try $0.addText(cheese.about) }
        try await addPart(labels.attributes, .heading) { page in
            for attribute in cheese.attributes {
                try page.addChips(attribute.label, attribute.values)
            }
        }
        try addChips(labels.tags, cheese.tags)

        try await addSection(labels.recipes, of: cheese.recipes) {
            try await $0.add($1, as: .entry)
        }
        try await addSection(labels.tastings, of: cheese.tastings) { try await $0.add($1) }
        try await addSection(labels.makes, of: cheese.batches) {
            try await $0.add($1, as: .entry)
        }
        if !cheese.photos.isEmpty {
            try startSection(labels.photos)
            try await addPhotos(cheese.photos, in: flow.layout.body)
        }
    }

    mutating func add(_ recipe: SharedRecipe, as standing: Standing) async throws {
        holdName(recipe.name, as: standing)
        flow.hold(text(recipe.kind, .caption), gap: PageLayout.lineGap)
        try await addPictures([recipe.image])
        try addChips(labels.cheeses, recipe.cheeses)
        try await addPart(labels.ingredients, standing.partRole) {
            try $0.addText(recipe.ingredients)
        }
        try await addPart(labels.steps, standing.partRole) { try $0.addText(recipe.steps) }
        try flow.releaseHeadings()
    }

    /// On a cheese's page the name of the cheese is left out.
    mutating func add(
        _ batch: SharedBatch,
        of cheese: String = "",
        as standing: Standing
    ) async throws {
        holdName(batch.name, as: standing)
        flow.hold(text(cheese, .caption), gap: PageLayout.lineGap)
        try addRow(labels.madeOn, batch.madeOn)
        try addRow(labels.recipe, batch.recipe)
        try addRow(labels.milkSource, batch.milkSource)
        try addRow(labels.aging, batch.aging)

        try await addPart(labels.journal, standing.partRole) { page in
            for entry in batch.journal { try await page.add(entry) }
        }
        if let verdict = batch.verdict {
            try await addPart(labels.verdict, standing.partRole) { page in
                try page.addRow(page.labels.opened, verdict.openedOn)
                try page.addText(verdict.rating)
                try page.addText(verdict.notes)
            }
        }
        try flow.releaseHeadings()
    }

    private mutating func add(_ entry: SharedJournalEntry) async throws {
        if let entryText = text(entry.text, .body) {
            try flow.addRow(text(entry.date, .caption), entryText)
        } else {
            try flow.addRow(nil, text(entry.date, .caption))
        }
        try await addPhotos(entry.photos, in: flow.layout.values)
    }

    private mutating func add(_ tasting: SharedTasting) async throws {
        holdName(tasting.date, as: .entry)
        flow.hold(text(tasting.rating, .body), gap: PageLayout.lineGap)
        try addRow(labels.bought, tasting.bought)
        try addText(tasting.notes)
        try await addPhotos(tasting.photos, in: flow.layout.body)
        try flow.releaseHeadings()
    }

    // MARK: Parts of a page

    private func text(_ string: String, _ role: PaperStyle.TextRole) -> StyledText? {
        StyledText(string, as: role, in: style)
    }

    private mutating func holdName(_ name: String, as standing: Standing) {
        flow.hold(text(name, standing.nameRole), gap: PageLayout.sectionGap)
    }

    /// Each section starts on a page of its own, so that one can be printed by itself.
    private mutating func startSection(_ title: String) throws {
        try flow.startPage()
        flow.hold(text(title, .title), gap: 0)
    }

    private mutating func addSection<Entry>(
        _ title: String,
        of entries: [Entry],
        add: (inout Self, Entry) async throws -> Void
    ) async throws {
        guard !entries.isEmpty else { return }
        try startSection(title)
        for entry in entries { try await add(&self, entry) }
    }

    /// A heading with what `add` puts under it, or nothing if that is nothing.
    private mutating func addPart(
        _ heading: String,
        _ role: PaperStyle.TextRole,
        add: (inout Self) async throws -> Void
    ) async throws {
        let waiting = flow.waitingHeadings
        let hasRule = role == .heading
        flow.hold(text(heading, role), gap: PageLayout.sectionGap, hasRule: hasRule)
        try await add(&self)
        flow.dropHeadings(downTo: waiting)
    }

    private mutating func addText(_ content: String) throws {
        try flow.add(text(content, .body))
    }

    private mutating func addRow(_ label: String, _ value: String) throws {
        try flow.addRow(text(label, .caption), text(value, .body))
    }

    private mutating func addChips(_ label: String, _ values: [String]) throws {
        try flow.addRow(text(label, .caption), chips: values.compactMap { text($0, .chip) })
    }

    // MARK: Photos

    /// The main pictures of a page, side by side.
    private mutating func addPictures(_ pictures: [SharedPhoto?]) async throws {
        let pictures = pictures.compactMap(\.self)
        try await addPhotos(
            pictures,
            across: pictures.count,
            height: PageLayout.pictureHeight,
            in: flow.layout.body
        )
    }

    /// Rows of photos, each photo with its credit and caption under it. Without a height
    /// they are given places as high as they are wide.
    private mutating func addPhotos(
        _ photos: [SharedPhoto],
        across count: Int = PageLayout.photosAcross,
        height: CGFloat? = nil,
        in column: PageColumn
    ) async throws {
        let columns = column.divided(into: count)
        var photos = photos[...]
        while !photos.isEmpty {
            var row: [PageFlow.PhotoCell] = []
            for (photo, column) in zip(photos, columns) {
                let box = CGSize(width: column.width, height: height ?? column.width)
                row.append(
                    PageFlow.PhotoCell(
                        photo: try await pagePhoto(photo, fitting: box),
                        credit: text(photo.credit, .caption),
                        caption: text(photo.caption, .caption)
                    )
                )
            }
            try flow.addPhotos(row, in: columns)
            photos = photos.dropFirst(columns.count)
        }
    }

    private func pagePhoto(
        _ photo: SharedPhoto,
        fitting box: CGSize
    ) async throws -> PagePhoto {
        try Task.checkCancellation()
        do {
            return try PagePhoto(await photo.original(), fitting: box, in: style)
        } catch {
            // A cancelled task makes reading fail too, and then the document is not wanted.
            try Task.checkCancellation()
            let reason = Self.reason(for: error)
            Logger.sharing.error("A photo is missing from a PDF: \(reason, privacy: .public)")
            return PagePhoto(missing: labels.missingPhoto, fitting: box, in: style)
        }
    }

    /// Only the kind of error, which a log may show to anyone. What an error says of itself
    /// can hold the name of a file.
    private static func reason(for error: any Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }
}

extension Logger {
    static let sharing = Logger(subsystem: "CheeseWizCore", category: "Sharing")
}
