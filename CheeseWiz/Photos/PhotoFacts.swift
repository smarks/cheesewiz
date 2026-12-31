import CheeseWizCore
import SwiftUI

/// What the viewer tells of a photo: its caption, to be changed where it stands, its date and
/// place, the tasting or note it is on, and whom it is by.
struct PhotoFacts: View {
    let book: OpenBook
    let photo: Photo
    /// Whether they stand beside the picture and not under it.
    let isWide: Bool
    let focus: FocusState<PhotoField?>.Binding
    @ScaledMetric private var width: CGFloat = 260
    @Environment(\.theme) private var theme

    var body: some View {
        FittedScroll {
            VStack(alignment: .leading, spacing: theme.spacing.gap) {
                caption
                ForEach([photo.dayTaken, photo.place, photo.origin].compactMap(\.self), id: \.self) {
                    Text($0).quietText()
                }
                if let credit = photo.credit { PhotoCredit(photo: photo, credit: credit) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.spacing.pageMargin.width)
            .padding(.vertical, theme.spacing.pageMargin.height)
        }
        .frame(maxWidth: isWide ? width : .infinity, maxHeight: isWide ? .infinity : nil, alignment: .top)
    }

    private var caption: some View {
        EditedInPlace(
            book: book, text: text, label: .photosCaption, prompt: .photosCaptionPrompt,
            lines: 1...20,
            identifier: "photo-caption",  // not displayed
            record: photo.recordIdentifier,
            field: .caption, focus: focus
        ) {
            TextField(text: text, prompt: Text(verbatim: ""), axis: .vertical) {}
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .focused(focus, equals: .caption)
                .onSubmit { focus.wrappedValue = nil }
                .accessibilityLabel(Text(.photosCaption))
                .accessibilityIdentifier("photo-caption")
        }
    }

    /// The field grows with its text, and so takes a line break where Return is pressed.
    private var text: Binding<String> {
        Binding {
            photo.caption
        } set: { typed in
            let edit = NameEdit(from: photo.caption, to: typed)
            // To take the cursor writes the same words back, and is no change.
            if edit.name != photo.caption { photo.caption = edit.name }
            if edit.endsTyping { focus.wrappedValue = nil }
        }
    }
}

/// The one field of the viewer that takes typing.
enum PhotoField: TypedField {
    case caption

    var label: LocalizedStringResource { .photosCaption }
}

/// Everything the license of a starter photo asks for: who made it, the license and the source
/// with their links, and what was changed. A reader's own photo can name its maker too.
private struct PhotoCredit: View {
    let photo: Photo
    let credit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(.photosCreditBy(credit)).quietText()
            if let changes = photo.changesMade { Text(changes).quietText() }
            FlowLayout(spacing: 16) {
                if let license = photo.license, let address = photo.licenseURL {
                    link(Text(license), to: address).accessibilityIdentifier("photo-license")
                }
                if let source = photo.sourceURL {
                    link(Text(.photosSource), to: source).accessibilityIdentifier("photo-source")
                }
            }
        }
    }

    private func link(_ title: Text, to address: URL) -> some View {
        Link(destination: address) { title.underline().touchTarget() }
    }
}
