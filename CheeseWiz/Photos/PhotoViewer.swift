import CheeseWizCore
import SwiftUI

/// The photo the viewer is at, and the order of those to go to from there. The order holds
/// still while the viewer is open, whatever becomes of the captions.
@MainActor
@Observable
final class PhotoViewing: Identifiable {
    var current: UUID
    private let order: [UUID]

    init(_ photo: Photo, among photos: [Photo]) {
        current = photo.recordIdentifier
        order = photos.map(\.recordIdentifier)
    }

    /// Those of the photos that are still there.
    fileprivate func ordered(_ photos: [Photo]) -> [Photo] {
        let known = Dictionary(photos.map { ($0.recordIdentifier, $0) }) { first, _ in first }
        return order.compactMap { known[$0] }
    }
}

extension View {
    /// Opens the viewer while there is something to view: over the whole screen, and on the
    /// Mac as a sheet of the window.
    func viewsPhotos(
        _ viewing: Binding<PhotoViewing?>, of photos: [Photo], in book: OpenBook
    ) -> some View {
        // However it is closed: on the Mac, Escape in the caption does not press its button.
        onChange(of: viewing.wrappedValue == nil) { _, isClosed in
            guard isClosed else { return }
            book.saveEdits()
            book.textUndos.forget(PhotoField.caption)
        }
        #if os(macOS)
            .sheet(item: viewing) { viewing in
                PhotoViewer(book: book, photos: viewing.ordered(photos), viewing: viewing)
                    .frame(
                        minWidth: 560, idealWidth: 900, maxWidth: .infinity,
                        minHeight: 420, idealHeight: 640, maxHeight: .infinity
                    )
            }
        #else
            .fullScreenCover(item: viewing) { viewing in
                PhotoViewer(book: book, photos: viewing.ordered(photos), viewing: viewing)
            }
        #endif
    }

    /// What a double-click on a button does on the Mac, beside what its clicks do.
    func onDoubleClick(_ action: @escaping () -> Void) -> some View {
        #if os(macOS)
            simultaneousGesture(TapGesture(count: 2).onEnded(action))
        #else
            self
        #endif
    }
}

/// One photo as large as the screen allows, with what is known of it, and the way to the
/// photos beside it.
struct PhotoViewer: View {
    let book: OpenBook
    let photos: [Photo]
    @Bindable var viewing: PhotoViewing
    @State private var isWide = false
    @FocusState private var focus: PhotoField?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        let index = photos.firstIndex { $0.recordIdentifier == viewing.current }
        let layout =
            isWide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        VStack(spacing: 0) {
            TroubleList(book: book)
            bar(index: index)
            layout {
                pictures.frame(maxWidth: .infinity, maxHeight: .infinity)
                if let index {
                    PhotoFacts(book: book, photo: photos[index], isWide: isWide, focus: $focus)
                        .id(viewing.current)
                }
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { isWide = $0 }
        .background { Rectangle().fill(theme.colors.paper).ignoresSafeArea() }
        #if os(macOS)
            // The arrows are for the photos until the caption's pencil is pressed.
            .background { OpeningFocus() }
        #endif
        .font(theme.fonts.body)
        .foregroundStyle(theme.colors.ink)
        .tint(theme.colors.accent)
        .onChange(of: focus) { if focus == nil { book.saveEdits() } }
        .onChange(of: viewing.current) {
            book.saveEdits()
            // Or the caption of the next photo takes the cursor, and is open.
            focus = nil
        }
        .onChange(of: photos.map(\.recordIdentifier)) { before, now in
            if !now.contains(viewing.current) { leavePhoto(standingIn: before, for: now) }
        }
    }

    // MARK: Moving between the photos

    /// The word Close gives way to a cross where the two sides do not fit beside each other
    /// with it, and in large text one stands above the other.
    private func bar(index: Int?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                waysOut(isWorded: true)
                Spacer(minLength: 0)
                arrows(index: index)
            }
            HStack(spacing: 8) {
                waysOut(isWorded: false)
                Spacer(minLength: 0)
                arrows(index: index)
            }
            VStack(alignment: .leading, spacing: 4) {
                waysOut(isWorded: false)
                arrows(index: index)
            }
        }
        .buttonStyle(PillButtonStyle())
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.pageMargin.width)
        .padding(.vertical, 4)
    }

    private func waysOut(isWorded: Bool) -> some View {
        HStack(spacing: 8) {
            HomeOnCover(book: book) { dismiss() }
            Button {
                dismiss()
            } label: {
                if isWorded {
                    Text(.photosClose).lineLimit(1)
                } else {
                    Image(systemName: "xmark")
                }
            }
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(Text(.photosClose))
            .accessibilityIdentifier("close-viewer")
        }
    }

    private func arrows(index: Int?) -> some View {
        HStack(spacing: 8) {
            if let index, photos.count > 1 {
                arrow(.previous, to: index - 1)
                Text(.photosPosition(index + 1, photos.count))
                    .quietText()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityIdentifier("viewer-position")
                arrow(.next, to: index + 1)
            }
        }
    }

    /// Disabled at either end, which "1 of 5" between the two arrows explains.
    private func arrow(_ direction: PageDirection, to index: Int) -> some View {
        Button {
            go(direction)
        } label: {
            Label(
                direction == .previous ? .photosPrevious : .photosNext,
                systemImage: direction.symbolName
            )
            .labelStyle(.iconOnly)
        }
        .disabled(!photos.indices.contains(index))
        // Not while the caption has the cursor: the Mac gives a key to the buttons first.
        .keyboardShortcut(
            focus == nil
                ? KeyboardShortcut(
                    direction == .previous ? .leftArrow : .rightArrow, modifiers: [])
                : nil
        )
        .accessibilityIdentifier(direction == .previous ? "previous-photo" : "next-photo")
    }

    /// Starts from the photo in view now, not from the one there was when the arrow was drawn:
    /// on the Mac a key was seen to go on doing what it did first.
    private func go(_ direction: PageDirection) {
        guard let index = photos.firstIndex(where: { $0.recordIdentifier == viewing.current })
        else { return }
        let other = direction == .previous ? index - 1 : index + 1
        guard photos.indices.contains(other) else { return }
        focus = nil
        withAnimation { viewing.current = photos[other].recordIdentifier }
    }

    /// The photo in view was deleted in another window. The one after it takes its place, or
    /// the one before when it was the last.
    private func leavePhoto(standingIn before: [UUID], for now: [UUID]) {
        let index = before.firstIndex(of: viewing.current) ?? 0
        let neighbors = before[index...] + before[..<index].reversed()
        if let neighbor = neighbors.first(where: now.contains) {
            viewing.current = neighbor
        } else {
            dismiss()
        }
    }

    @ViewBuilder
    private var pictures: some View {
        #if os(macOS)
            if let photo = photos.first(where: { $0.recordIdentifier == viewing.current }) {
                ViewedPicture(photo: photo, originals: book.photoOriginals).id(viewing.current)
            }
        #else
            TabView(selection: $viewing.current) {
                ForEach(photos, id: \.recordIdentifier) { photo in
                    // Only the one in view is held at its full size.
                    if photo.recordIdentifier == viewing.current {
                        ViewedPicture(photo: photo, originals: book.photoOriginals)
                            .tag(photo.recordIdentifier)
                    } else {
                        PhotoThumbnail(photo: photo, contentMode: .fit).tag(photo.recordIdentifier)
                    }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        #endif
    }
}

/// The full-size image of a photo, reduced to what the screen can show, and all of it once the
/// reader has zoomed in so far that this would not do. Its thumbnail stands there until the
/// image has been read, and stays when it cannot be.
private struct ViewedPicture: View {
    let photo: Photo
    let originals: PhotoOriginals
    @State private var size = CGSize.zero
    @State private var zoom: CGFloat = 1
    @State private var picture: CGImage?
    /// The image at its own size, which can take fifty megabytes: only while zoomed in.
    @State private var whole: CGImage?
    @State private var failure: String?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(spacing: 8) {
            if let picture {
                ZoomablePicture(picture: whole ?? picture, zoom: $zoom)
            } else {
                PhotoThumbnail(photo: photo, contentMode: .fit)
            }
            if let failure { Text(failure).quietText().multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
        .task(id: longestSide) {
            if longestSide > 0, let read = await read(longestSide) { picture = read }
        }
        .task(id: needsWhole) { whole = needsWhole ? await read(.max) : nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: photo.spokenName))
        .accessibilityValue(Text(verbatim: spokenValue))
        .accessibilityAddTraits(.isImage)
        .accessibilityZoomAction { action in
            guard picture != nil else { return }
            zoom = Zoom.next(after: zoom, isCloser: action.direction == .zoomIn)
        }
        .accessibilityIdentifier("viewer-picture")
    }

    /// Why there is no picture, or how far it is zoomed in.
    private var spokenValue: String {
        if let failure { return failure }
        return zoom > 1 ? Double(zoom).formatted(.percent.precision(.fractionLength(0))) : ""
    }

    /// The pixels to read for the place it has. In steps, so that a window being resized does
    /// not read it again all the time.
    private var longestSide: Int {
        Int((max(size.width, size.height) * displayScale / 1_024).rounded(.up)) * 1_024
    }

    /// Whether each pixel of the reduced picture covers more than one of the screen's, and
    /// there are more to be had.
    private var needsWhole: Bool {
        guard let picture, max(picture.width, picture.height) >= longestSide else { return false }
        let fit = min(size.width / CGFloat(picture.width), size.height / CGFloat(picture.height))
        return zoom * fit * displayScale > 1
    }

    /// Nil when it cannot be read, or the reader has gone on meanwhile.
    private func read(_ longestSide: Int) async -> CGImage? {
        do {
            let read = try await originals.picture(
                of: photo.recordIdentifier, longestSide: longestSide
            )
            failure = nil
            return Task.isCancelled ? nil : read
        } catch is CancellationError {
            return nil
        } catch {
            failure = error.photoReason
            return nil
        }
    }
}
