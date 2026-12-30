import CheeseWizCore
import SwiftUI

extension View {
    /// Adds a picture that is taken with an iPhone or iPad from the Mac's File menu.
    ///
    /// It is for a screen whose photos all go to one owner. The menu says nothing of which
    /// part of the window is meant, and SwiftUI gives the picture to the first that offers.
    func takesPhotosFromDevices(for owner: PhotoOwner, in book: OpenBook) -> some View {
        #if os(macOS)
            // The menu asks for each kind by name, and `image` alone would answer to none.
            importsItemProviders([.image, .heic, .jpeg, .png, .tiff]) { providers in
                let photos = providers.map { ChosenPhoto(handedOver: $0, isOnlyCopy: true) }
                book.photoImports.add(photos, to: owner, in: book)
                return !photos.isEmpty
            }
            .onReceive(
                NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)
            ) { _ in
                NSApp.keyWindow?.letItsPageAnswer()
            }
        #else
            self
        #endif
    }
}

#if os(macOS)
    extension NSWindow {
        /// The File menu asks whoever has the keys who would take a picture. While no field is
        /// in use that is the window, which answers for nobody in it, and the menu would offer
        /// nothing.
        func letItsPageAnswer() {
            if firstResponder === self { makeFirstResponder(contentView) }
        }
    }
#endif
