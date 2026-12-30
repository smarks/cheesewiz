import CheeseWizCore
import SwiftUI

/// All photos of a page in a grid: to look at, sort and add to, and to choose from for
/// deleting, for exporting and for the picture that stands for the page.
///
/// On iPhone and iPad a tap opens the viewer, or chooses while the reader is choosing. On the
/// Mac a click chooses, Command-click chooses one more, and a double-click opens the viewer.
struct PhotoGallery: View {
    let book: OpenBook
    let owner: PhotoOwner
    /// The name of the page.
    let name: String
    let photos: PagePhotos
    let makeDefault: (Photo) -> Void

    @State private var order = PhotoOrder.dateTaken
    @State private var choice: Set<UUID> = []
    @State private var isChoosing = false
    @State private var source: PhotoSource?
    @State private var viewing: PhotoViewing?
    @State private var deletion: PhotoDeletion?
    /// Another once the reader goes on to something else here. A share asked for before that
    /// then waits in its row, and does not open over what they are doing.
    @State private var visit = UUID()
    @State private var columnCount = 3
    @Environment(\.theme) private var theme

    var body: some View {
        let sorted = order.sorted(photos.all)
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.sectionGap) {
                    Text(title)
                        .font(theme.fonts.title)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("page-title")
                    if sorted.isEmpty {
                        Text(.pagePhotosNone).quietText()
                    } else {
                        if sorted.count > 1 { OrderMenu(order: $order) }
                        grid(of: sorted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, theme.spacing.pageMargin.width)
                .padding(.vertical, theme.spacing.pageMargin.height)
            }
            .takesDroppedPhotos(for: owner, in: book)
            .takesPhotosFromDevices(for: owner, in: book)
            // In sight however far a long gallery is scrolled.
            FittedScroll {
                VStack(alignment: .leading, spacing: 0) {
                    Group {
                        PhotoImportRows(book: book, owner: owner)
                        PhotoExportRows(exports: book.photoExports)
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, theme.spacing.pageMargin.width)
            }
            GalleryBar(
                exports: book.photoExports,
                gallery: PhotoExports.Gallery(
                    page: owner.recordIdentifier, name: name, visit: visit
                ),
                isEmpty: sorted.isEmpty,
                chosen: sorted.filter { choice.contains($0.recordIdentifier) },
                defaultPhoto: photos.defaultPhoto,
                isChoosing: $isChoosing,
                source: $source,
                deletion: $deletion,
                makeDefault: makeDefault
            )
        }
        #if os(macOS)
            .background { keys }
        #endif
        .onChange(of: isChoosing) { choice = [] }
        .onChange(of: viewing != nil || deletion != nil || source != nil) { visit = UUID() }
        .addsPhotos(from: $source, to: owner, in: book)
        .deletesPhotos($deletion, in: book) {
            choice = []
            isChoosing = false
        }
        .viewsPhotos($viewing, of: sorted, in: book)
        .navigationTitle(Text(title))
        // The page has it, in type that grows and with room to wrap.
        .toolbar(removing: .title)
    }

    private var title: LocalizedStringResource { .photosTitle(name) }

    #if os(macOS)
        // MARK: The keys

        /// What the keys do in the Photos app and in the Finder. The bar has Delete.
        private var keys: some View {
            Group {
                ForEach([KeyEquivalent.return, .space], id: \.self) { key in
                    Button("", action: viewChosen)
                        .keyboardShortcut(key, modifiers: [])
                        .disabled(choice.count != 1)
                }
                Button("") { choice = Set(photos.all.map(\.recordIdentifier)) }
                    .keyboardShortcut("a")  // not displayed
                    .disabled(photos.all.isEmpty)
            }
            .opacity(0)
            .accessibilityHidden(true)
        }

        private func viewChosen() {
            let sorted = order.sorted(photos.all)
            if let photo = sorted.first(where: { choice.contains($0.recordIdentifier) }) {
                view(photo, among: sorted)
            }
        }
    #endif

    // MARK: The grid

    private func grid(of sorted: [Photo]) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: columnCount
            ),
            spacing: 14
        ) {
            ForEach(sorted, id: \.recordIdentifier) { photo in
                let isChosen = choice.contains(photo.recordIdentifier)
                Button {
                    press(photo, among: sorted)
                } label: {
                    GalleryCell(
                        photo: photo,
                        isDefault: photo === photos.defaultPhoto,
                        isChosen: isChosen
                    )
                }
                .buttonStyle(.plain)
                .onDoubleClick { view(photo, among: sorted) }
                .accessibilityAddTraits(isChosen ? .isSelected : [])
                .accessibilityAction(named: Text(.photosOpen)) { view(photo, among: sorted) }
                .accessibilityIdentifier("gallery-photo")
            }
        }
        .onGeometryChange(for: Int.self) { grid in
            max(3, Int(grid.size.width / 170))
        } action: { count in
            columnCount = count
        }
    }

    private func press(_ photo: Photo, among sorted: [Photo]) {
        #if os(macOS)
            if NSEvent.modifierFlags.contains(.command) {
                choice.formSymmetricDifference([photo.recordIdentifier])
            } else {
                choice = [photo.recordIdentifier]
            }
        #else
            if isChoosing {
                choice.formSymmetricDifference([photo.recordIdentifier])
            } else {
                view(photo, among: sorted)
            }
        #endif
    }

    private func view(_ photo: Photo, among sorted: [Photo]) {
        viewing = PhotoViewing(photo, among: sorted)
    }
}

/// A photo in the grid, with a star on the picture that stands for the page, its caption, and
/// where it comes from when that is a tasting or a journal note.
private struct GalleryCell: View {
    let photo: Photo
    let isDefault: Bool
    let isChosen: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PhotoThumbnail(photo: photo)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
                        .strokeBorder(theme.colors.accent, lineWidth: isChosen ? 4 : 0)
                }
                .overlay(alignment: .topLeading) {
                    if isDefault {
                        badge(Image(systemName: "star.fill"))
                            .accessibilityLabel(Text(.photosDefault))
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if isChosen {
                        badge(Image(systemName: "checkmark")).accessibilityHidden(true)
                    }
                }
            if let caption = photo.captionToShow {
                Text(caption).lineLimit(3).accessibilityHidden(true)
            }
            if let origin = photo.origin { Text(origin).quietText() }
        }
        .font(theme.fonts.caption)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        // Three across leave a word no more room than this. The viewer has all of it, larger.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .combine)
    }

    private func badge(_ symbol: Image) -> some View {
        symbol
            .foregroundStyle(theme.colors.accent)
            .padding(5)
            .background(theme.colors.paper, in: .circle)
            .overlay { Circle().strokeBorder(theme.colors.outline) }
            .padding(5)
    }
}

private struct OrderMenu: View {
    @Binding var order: PhotoOrder

    var body: some View {
        Menu {
            Picker(selection: $order) {
                ForEach(PhotoOrder.allCases, id: \.self) { Text($0.title) }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
        } label: {
            Text(.photosOrder(String(localized: order.title)))
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(PillButtonStyle())
        .accessibilityIdentifier("photo-order")
    }
}

extension PhotoOrder {
    fileprivate var title: LocalizedStringResource {
        switch self {
        case .name: .photosOrderName
        case .dateTaken: .photosOrderDate
        case .place: .photosOrderPlace
        }
    }
}
