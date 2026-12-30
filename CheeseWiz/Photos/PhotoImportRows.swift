import CheeseWizCore
import SwiftUI

/// How many photos are being added here, and a row for those that were refused, which stays
/// until it is dismissed.
struct PhotoImportRows: View {
    let book: OpenBook
    let owner: PhotoOwner

    var body: some View {
        let imports = book.photoImports
        let count = imports.count(beingAddedTo: owner)
        if count > 0 {
            PhotoProgressRow(
                message: .photosAdding(count),
                identifier: "photos-adding"  // not displayed
            ) { imports.cancel(for: owner) }
        }
        ForEach(imports.refusals(for: owner)) { refusal in
            PhotoNoticeRow(
                message: refusal.message,
                reason: refusal.reason,
                isForSettings: refusal.isForSettings,
                isNews: { imports.isNews(refusal) },
                tryAgain: refusal.photos.isEmpty
                    ? nil : { imports.tryAgain(refusal, for: owner, in: book) },
                losesPhotos: refusal.countOfOnlyCopies > 0,
                identifier: "photo-refused"  // not displayed
            ) { imports.dismiss(refusal) }
        }
    }
}

/// What the app is busy with, for as long as it is, and a way to call it off.
struct PhotoProgressRow: View {
    let message: LocalizedStringResource
    let identifier: String
    var cancel: (() -> Void)?

    var body: some View {
        RowOrStack(spacing: 8) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).accessibilityHidden(true)
                Text(message).quietText().accessibilityIdentifier(identifier)
            }
            if let cancel {
                Button(.photosCancelAdding, action: cancel)
                    .buttonStyle(PillButtonStyle())
                    .accessibilityIdentifier("\(identifier)-cancel")
            }
        }
    }
}
