import CheeseWizCore
import SwiftUI

/// The bar at the foot of the gallery. The Mac has all of it at once. On iPhone and iPad what
/// is done with chosen photos takes the place of the plus while the reader is choosing.
struct GalleryBar: View {
    let exports: PhotoExports
    let gallery: PhotoExports.Gallery
    let isEmpty: Bool
    let chosen: [Photo]
    let defaultPhoto: Photo?
    @Binding var isChoosing: Bool
    @Binding var source: PhotoSource?
    @Binding var deletion: PhotoDeletion?
    let makeDefault: (Photo) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PageRule()
            Group {
                if hasActions {
                    Text(state).quietText().accessibilityIdentifier("gallery-state")
                }
                FlowLayout(spacing: 8) {
                    if !isChoosing { AddPhotosMenu(source: $source).menuStyle(.button) }
                    if hasActions { actions }
                    #if os(iOS)
                        if !isEmpty {
                            Button(isChoosing ? .photosChoosingDone : .photosSelect) {
                                isChoosing.toggle()
                            }
                            .accessibilityIdentifier("select-photos")
                        }
                    #endif
                }
                .buttonStyle(PillButtonStyle())
                // Not on the button, which can be gone by the time the files are ready.
                .opensShareSheet(for: share)
            }
            .padding(.horizontal, theme.spacing.pageMargin.width)
        }
        .padding(.bottom, 4)
        .background(theme.colors.paper)
    }

    /// Closing the share sheet ends the export.
    private var share: Binding<PhotoExports.Share?> {
        Binding {
            exports.share(askedForIn: gallery)
        } set: { share in
            if share == nil, let shared = exports.share(askedForIn: gallery) {
                exports.dismiss(shared)
            }
        }
    }

    private var hasActions: Bool {
        #if os(macOS)
            !isEmpty
        #else
            isChoosing
        #endif
    }

    /// How many are chosen, and why a button beside it is disabled.
    private var state: LocalizedStringResource {
        switch chosen.count {
        case 0: .photosChooseFirst
        case 1: chosen.first === defaultPhoto ? .photosChosenIsDefault : .photosChosenOne
        default: .photosChosenSeveral(chosen.count)
        }
    }

    @ViewBuilder
    private var actions: some View {
        Button {
            deletion = PhotoDeletion(chosen)
        } label: {
            ZStack {
                // As high as the star beside it.
                Image(systemName: "star").hidden()
                Label(.photosDeleteChosen, systemImage: "minus").labelStyle(.iconOnly)
            }
        }
        .keyboardShortcut(.deleteKey, modifiers: [])
        .disabled(chosen.isEmpty)
        .accessibilityIdentifier("delete-photos")
        Button {
            if let photo = chosen.first { makeDefault(photo) }
        } label: {
            Label(.photosMakeDefault, systemImage: "star").labelStyle(.iconOnly)
        }
        .disabled(chosen.count != 1 || chosen.first === defaultPhoto)
        .accessibilityIdentifier("make-default")
        exportButton
            // A row above the bar says that they are on their way.
            .disabled(chosen.isEmpty || exports.isUnderWay(from: gallery))
            .accessibilityIdentifier("export-photos")
    }

    @ViewBuilder
    private var exportButton: some View {
        #if os(macOS)
            Button(.photosExport) { exports.share(chosen, from: gallery) }
        #else
            Menu {
                Button(.photosAddToPhotos, systemImage: "photo.badge.plus") {
                    exports.add(chosen, from: gallery, to: .system)
                }
                Button(.photosShare, systemImage: "square.and.arrow.up") {
                    exports.share(chosen, from: gallery)
                }
            } label: {
                Text(.photosExport)
            }
            .menuStyle(.button)
        #endif
    }
}

extension KeyEquivalent {
    /// The key above Return. On the Mac it sends another character than SwiftUI's `delete`,
    /// and a button with that was seen not to answer to it.
    fileprivate static var deleteKey: KeyEquivalent {
        #if os(macOS)
            "\u{7F}"  // not displayed
        #else
            .delete
        #endif
    }
}
