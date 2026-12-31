import Foundation

/// One step back for the whole text of a field, to how it stood when the reader began to
/// change it, and from there forward again. It holds words and no record, so that it can
/// outlive the record they were in.
struct TextUndo {
    /// What a press puts in the field.
    struct Offer: Equatable {
        let text: String
        let isRedo: Bool
    }

    /// The text as it stood when the field was opened, until the field is left.
    private var opening: String?
    /// What is offered as long as the field reads `text`. If that changes in some other way
    /// than by typing, there is nothing to put back any more.
    private var step: (text: String, offer: Offer)?

    mutating func begin(at text: String) {
        // Still open for all that is known here if the field went away without being left, as
        // a caption does when the next photo comes.
        finish(at: text)
        opening = text
    }

    /// A field that is left as it was found keeps what it had to put back before. A space
    /// more at the end is no change.
    mutating func finish(at text: String) {
        if let opening, opening.withoutOuterSpace != text.withoutOuterSpace {
            step = (text, Offer(text: opening, isRedo: false))
        }
        opening = nil
    }

    func offer(at text: String) -> Offer? {
        if let opening, opening != text { return Offer(text: opening, isRedo: false) }
        // A name is saved without the space that a suggestion of the keyboard leaves at its end.
        guard let step, step.text.withoutOuterSpace == text.withoutOuterSpace,
            step.offer.text != text
        else { return nil }
        return step.offer
    }

    /// The text to put in the field, which from then on offers the one it has now.
    mutating func take(at text: String) -> String? {
        guard let offer = offer(at: text) else { return nil }
        step = (offer.text, Offer(text: text, isRedo: !offer.isRedo))
        return offer.text
    }
}

extension String {
    fileprivate var withoutOuterSpace: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// What can be put back in the fields of the place the reader is at and of the screens open
/// on it. It is kept until the page is turned or the screen is closed.
struct TextUndos {
    /// A field, told from all others in the book.
    struct Place: Hashable {
        let record: UUID
        let field: AnyHashable
    }

    private var kept: [Place: (undo: TextUndo, screens: Int)] = [:]

    /// `screens` is how many are open, the one with the field among them.
    mutating func begin(_ place: Place, at text: String, under screens: Int) {
        var undo = kept[place]?.undo ?? TextUndo()
        undo.begin(at: text)
        kept[place] = (undo, screens)
    }

    /// Of a field that is forgotten already this is not heard: it is on a page or a screen
    /// that is sliding away.
    mutating func finish(_ place: Place, at text: String) { kept[place]?.undo.finish(at: text) }

    func offer(_ place: Place, at text: String) -> TextUndo.Offer? {
        kept[place]?.undo.offer(at: text)
    }

    mutating func take(_ place: Place, at text: String) -> String? {
        kept[place]?.undo.take(at: text)
    }

    /// Leaves what belongs to the place and to the screens that are still open.
    mutating func forget(above screens: Int) { kept = kept.filter { $0.value.screens <= screens } }

    /// For a field of a sheet, which is not among the screens.
    mutating func forget(_ field: some Hashable) {
        kept = kept.filter { $0.key.field != AnyHashable(field) }
    }
}
