import CheeseWizCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Where photos can be added from.
enum PhotoSource {
    case camera
    case photos
    case files
}

/// The plus: a menu of the places photos can be added from. `addsPhotos(from:to:in:)` on a
/// view around it opens the place that is chosen.
struct AddPhotosMenu: View {
    @Binding var source: PhotoSource?

    var body: some View {
        Menu {
            #if os(iOS)
                if Camera.current.isThere {
                    Button(.photosFromCamera, systemImage: "camera") { source = .camera }
                }
            #endif
            Button(.photosFromPhotos, systemImage: "photo.on.rectangle") { source = .photos }
            Button(.photosFromFiles, systemImage: "folder") { source = .files }
        } label: {
            Label(.photosAdd, systemImage: "plus").labelStyle(.iconOnly)
        }
        .menuIndicator(.hidden)
        .accessibilityIdentifier("add-photos")
    }
}

extension View {
    /// Opens the system's panel for a source, and adds what is chosen there. It belongs on a
    /// view that stays while the device is turned: a panel closes with the view it is on,
    /// and the choice is lost.
    func addsPhotos(
        from source: Binding<PhotoSource?>, to owner: PhotoOwner, in book: OpenBook
    ) -> some View {
        modifier(AddsPhotos(source: source, owner: owner, book: book))
    }
}

private struct AddsPhotos: ViewModifier {
    @Binding var source: PhotoSource?
    let owner: PhotoOwner
    let book: OpenBook
    @State private var picked: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: isOpen(.photos), selection: $picked, matching: .images)
            .onChange(of: picked) {
                guard !picked.isEmpty else { return }
                add(picked.map(ChosenPhoto.init))
                // So that the same photos can be picked again.
                picked = []
            }
            .fileImporter(
                isPresented: isOpen(.files),
                allowedContentTypes: [.image],
                allowsMultipleSelection: true
            ) { choice in
                add(files: choice)
            }
            #if os(iOS)
                .takesPhotos(from: $source) {
                    book.photoImports.refuseChoice(
                        because: String(localized: .photosReasonNoCamera), isForSettings: true,
                        for: owner
                    )
                } add: {
                    add([$0])
                }
            #endif
            #if DEBUG
                // A UI test cannot work the system's panel, and gets files made for it.
                .onChange(of: source) {
                    guard source == .files, FixturePhotos.areAskedFor else { return }
                    source = nil
                    add(files: Result { try FixturePhotos.files() })
                }
            #endif
    }

    private func isOpen(_ panel: PhotoSource) -> Binding<Bool> {
        Binding {
            #if DEBUG
                if panel == .files, FixturePhotos.areAskedFor { return false }
            #endif
            return source == panel
        } set: { isOpen in
            if !isOpen, source == panel { source = nil }
        }
    }

    private func add(files choice: Result<[URL], any Error>) {
        switch choice {
        case .success(let files): add(files.map { ChosenPhoto($0) })
        case .failure(let error):
            book.photoImports.refuseChoice(because: error.localizedDescription, for: owner)
        }
    }

    private func add(_ photos: [ChosenPhoto]) {
        book.photoImports.add(photos, to: owner, in: book)
    }
}
