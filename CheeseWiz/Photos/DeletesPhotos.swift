import CheeseWizCore
import SwiftUI

extension View {
    /// Asks before photos are destroyed, and destroys them. `whenAgreed` is called first, to
    /// let go of them.
    func deletesPhotos(
        _ deletion: Binding<PhotoDeletion?>, in book: OpenBook, whenAgreed: @escaping () -> Void
    ) -> some View {
        asks(
            Binding {
                deletion.wrappedValue.map { asked in
                    Question(
                        title: asked.title,
                        message: asked.message,
                        confirm: .photosDeleteConfirm(asked.photos.count)
                    ) {
                        whenAgreed()
                        book.change { try $0.delete(asked.photos) }
                    }
                }
            } set: { question in
                if question == nil { deletion.wrappedValue = nil }
            }
        )
    }
}
