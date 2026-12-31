import CheeseWizCore
import SwiftUI

/// The photos and the map of a cheese's page: the picture of the photo that is chosen, or of
/// the default, three thumbnails to choose from, and a pin for each region. Where there is
/// room the three stand side by side, as on the Mac, and otherwise one under the other.
struct MediaArea: View {
    let book: OpenBook
    let cheese: Cheese

    /// The photo whose thumbnail was pressed, by its record identifier.
    @State private var choice: UUID?
    @State private var enlarged: MediaPart?
    @State private var width: CGFloat = 0
    @State private var deletion: PhotoDeletion?
    @State private var source: PhotoSource?
    @State private var viewing: PhotoViewing?
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let photos = book.snapshot.pagePhotos(of: cheese)
        // A photo that new ones have pushed out of the three is no longer the one chosen:
        // minus would delete what no thumbnail shows as chosen.
        let chosen = photos.all.prefix(Thumbnails.count).first { $0.recordIdentifier == choice }
        let shown = chosen ?? photos.defaultPhoto
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            // The part that is enlarged lies over both, which stay where they are, unseen. So
            // it is as high as both are, in a device that is turned meanwhile too, and the
            // small map is still the same one afterward.
            parts(photos: photos.all, chosen: chosen, shown: shown)
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(enlarged == nil ? 1 : 0)
                .disabled(enlarged != nil)
                .allowsHitTesting(enlarged == nil)
                .accessibilityHidden(enlarged != nil)
                .overlay {
                    ZStack {
                        switch enlarged {
                        case .picture: picture(shown, contentMode: .fit)
                        case .map: map(isStill: false)
                        case nil: EmptyView()
                        }
                    }
                    // While it fades away it would take the presses meant for what is under it.
                    .allowsHitTesting(enlarged != nil)
                }
            if enlarged == .picture { CreditLine(photo: shown) }
            if enlarged != nil { importRows }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .takesPhotosFromDevices(for: .cheese(cheese), in: book)
        .addsPhotos(from: $source, to: .cheese(cheese), in: book)
        .deletesPhotos($deletion, in: book) { choice = nil }
        .viewsPhotos($viewing, of: photos.all, in: book)
    }

    /// Under the part that is enlarged, and otherwise among the parts.
    private var importRows: some View {
        PhotoImportRows(book: book, owner: .cheese(cheese))
    }

    private func view(_ photo: Photo) {
        viewing = PhotoViewing(photo, among: book.snapshot.pagePhotos(of: cheese).all)
    }

    // MARK: The two arrangements

    @ViewBuilder
    private func parts(photos: [Photo], chosen: Photo?, shown: Photo?) -> some View {
        let thumbnails = Thumbnails(photos: photos, choice: $choice, view: view)
        let row = HStack(spacing: 6) { thumbnails }
            .takesDroppedPhotos(for: .cheese(cheese), in: book)
        let controls = PhotoControls(
            book: book, cheese: cheese, photoCount: photos.count, chosen: chosen, source: $source
        ) { deletion = PhotoDeletion([$0]) }

        let sideBySide = VStack(alignment: .leading, spacing: theme.spacing.gap) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: theme.spacing.gap) {
                    VStack(spacing: theme.spacing.gap) { thumbnails }
                        .takesDroppedPhotos(for: .cheese(cheese), in: book)
                    controls
                }
                .frame(width: columnWidth)
                VStack(alignment: .leading, spacing: 4) {
                    picture(shown).frame(height: 230)
                    CreditLine(photo: shown)
                }
                HeightToFit(least: 270) { map(isStill: true) }
            }
            MinusReason(hasPhotos: !photos.isEmpty, hasChoice: chosen != nil)
            if enlarged == nil { importRows }
        }
        let stacked = VStack(alignment: .leading, spacing: theme.spacing.gap) {
            picture(shown).aspectRatio(2, contentMode: .fit)
            CreditLine(photo: shown)
            BesideWhereItFits(spacing: 6, lineSpacing: theme.spacing.gap) {
                row
                controls
            }
            MinusReason(hasPhotos: !photos.isEmpty, hasChoice: chosen != nil)
            if enlarged == nil { importRows }
            HeightToFit(least: min(mapHeight, 360)) { map(isStill: true) }
        }
        // By the width, and not with a `ViewThatFits`, which makes the arrangement it turns to
        // only as it is laid out. While something moves iOS 26 does that away from the main
        // thread, where the closure of a `ForEach` ends the app.
        if width < Self.leastWidthSideBySide || typeSize.isAccessibilitySize {
            stacked
        } else {
            sideBySide
        }
    }

    private static let leastWidthSideBySide: CGFloat = 560

    /// Room for plus and minus side by side, at the size a finger needs.
    @ScaledMetric private var columnWidth: CGFloat = 98
    @ScaledMetric private var mapHeight: CGFloat = 200

    // MARK: The picture and the map

    private func picture(_ photo: Photo?, contentMode: ContentMode = .fill) -> some View {
        Group {
            if let photo {
                PhotoThumbnail(photo: photo, contentMode: contentMode)
                    .id(photo.recordIdentifier)
                    .contentShape(.rect)
                    .onTapGesture(count: pressesToView) { view(photo) }
                    .accessibilityAddTraits(.isImage)
                    .accessibilityHint(Text(.photosOpenHint))
                    .accessibilityAction { view(photo) }
            } else {
                EmptyFrame { Text(.pagePictureNone).quietText() }
            }
        }
        .accessibilityIdentifier("page-picture")
        .takesDroppedPhotos(for: .cheese(cheese), in: book)
        .overlay(alignment: .topTrailing) {
            // The last photo can go while its picture is enlarged.
            if photo != nil || enlarged == .picture {
                EnlargeButton(part: .picture, enlarged: $enlarged)
            }
        }
    }

    #if os(macOS)
        private let pressesToView = 2
    #else
        private let pressesToView = 1
    #endif

    /// Still while it stands beside the picture or under it, so that a drag scrolls the page.
    private func map(isStill: Bool) -> some View {
        let regions = book.snapshot.values(tickedOn: cheese).filter { value in
            book.kinds.kind(forKey: value.kindKey)?.geocodes == true
        }
        return RegionMap(
            regions: regions.compactMap(MappedRegion.init),
            unplaced: regions.filter { $0.place == nil }.map(\.name),
            isStill: isStill
        )
        .overlay(alignment: .topTrailing) { EnlargeButton(part: .map, enlarged: $enlarged) }
    }
}

/// Gives the map this height, or more where its words need it. A `RegionMap` that is too low
/// for its map and its words scrolls, and takes the drags that are meant for the page.
struct HeightToFit: Layout {
    let least: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        let needed = subviews.map { map in
            map.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        }
        // The map answers with the height of all that scrolls, which is the height it has once
        // that is enough. So this goes up in steps, each a little over a whole point: never
        // short by the last digits of a sum, and the same again for a map that has it already.
        let whole = ((needed.map(\.height).max() ?? 0) - 0.21).rounded(.up)
        return CGSize(width: needed.map(\.width).max() ?? 0, height: max(least, whole + 0.2))
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        for map in subviews { map.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

/// Two views side by side where both have room for their ideal width, and otherwise the second
/// under the first. Side by side the first takes the room that is left. Both are there all
/// along: see `MediaArea` for why it is no `ViewThatFits`.
struct BesideWhereItFits: Layout {
    let spacing: CGFloat
    let lineSpacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        let frames = frames(of: subviews, inWidth: proposal.width)
        return frames.first.union(frames.second).size
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let frames = frames(of: subviews, inWidth: bounds.width)
        for (view, frame) in zip(subviews, [frames.first, frames.second]) {
            view.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    /// Without a width, as wide as the two are side by side.
    private func frames(
        of subviews: Subviews, inWidth offered: CGFloat?
    ) -> (first: CGRect, second: CGRect) {
        let ideal = subviews[1].sizeThatFits(.unspecified)
        let least = subviews[0].sizeThatFits(.unspecified).width
        let width = offered ?? least + spacing + ideal.width
        let left = width - spacing - ideal.width
        guard left >= least else {
            let line = ProposedViewSize(width: width, height: nil)
            let first = subviews[0].sizeThatFits(line)
            let second = subviews[1].sizeThatFits(line)
            return (
                CGRect(origin: .zero, size: first),
                CGRect(origin: CGPoint(x: 0, y: first.height + lineSpacing), size: second)
            )
        }
        let first = subviews[0].sizeThatFits(ProposedViewSize(width: left, height: nil))
        let height = max(first.height, ideal.height)
        return (
            CGRect(origin: CGPoint(x: 0, y: (height - first.height) / 2), size: first),
            CGRect(
                origin: CGPoint(x: first.width + spacing, y: (height - ideal.height) / 2),
                size: ideal
            )
        )
    }
}

private enum MediaPart {
    case picture
    case map
}

/// Makes the picture or the map fill the media area, and small again.
private struct EnlargeButton: View {
    let part: MediaPart
    @Binding var enlarged: MediaPart?
    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            enlarged = enlarged == nil ? part : nil
        } label: {
            Label(title, systemImage: symbolName)
                .labelStyle(.iconOnly)
                .font(theme.fonts.caption)
                .foregroundStyle(theme.colors.ink)
                .padding(7)
                .background(theme.colors.paper, in: .circle)
                .overlay { Circle().strokeBorder(theme.colors.outline) }
                .touchTarget()
        }
        .buttonStyle(.plain)
        // It lies on the picture, which text of any size would hide.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(4)
        .accessibilityIdentifier(part == .picture ? "enlarge-picture" : "enlarge-map")
    }

    private var title: LocalizedStringResource {
        switch (part, enlarged) {
        case (.picture, nil): .photosEnlargePicture
        case (.map, nil): .photosEnlargeMap
        default: .photosShowBoth
        }
    }

    private var symbolName: String {
        enlarged == nil
            ? "arrow.up.left.and.arrow.down.right"  // not displayed
            : "arrow.down.right.and.arrow.up.left"  // not displayed
    }
}

/// The first three photos, to press for a look at one, with empty frames for those there are
/// not. Pressing the one that is chosen goes back to the default picture. A double-click on
/// the Mac opens the viewer.
private struct Thumbnails: View {
    let photos: [Photo]
    @Binding var choice: UUID?
    let view: (Photo) -> Void
    @Environment(\.theme) private var theme

    static let count = 3

    var body: some View {
        ForEach(photos.prefix(Self.count), id: \.recordIdentifier) { photo in
            let isChosen = photo.recordIdentifier == choice
            Button {
                choice = isChosen ? nil : photo.recordIdentifier
            } label: {
                PhotoThumbnail(photo: photo)
                    .frame(minWidth: leastWidth, maxWidth: .infinity)
                    .frame(height: height)
                    .overlay {
                        RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
                            .strokeBorder(theme.colors.accent, lineWidth: isChosen ? 4 : 0)
                    }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onDoubleClick {
                // Its two clicks have chosen the photo and let it go again.
                choice = photo.recordIdentifier
                view(photo)
            }
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            .accessibilityIdentifier("page-thumbnail")
        }
        ForEach(photos.count..<max(photos.count, Self.count), id: \.self) { _ in
            EmptyFrame { Spacer() }
                .frame(minWidth: leastWidth, maxWidth: .infinity)
                .frame(height: height)
                .accessibilityHidden(true)
        }
    }

    private let height: CGFloat = 52
    private let leastWidth: CGFloat = 48
}

/// Plus, minus and Show all.
private struct PhotoControls: View {
    let book: OpenBook
    let cheese: Cheese
    let photoCount: Int
    let chosen: Photo?
    @Binding var source: PhotoSource?
    let askToDelete: (Photo) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        FlowLayout(spacing: 4) {
            AddPhotosMenu(source: $source)
                .menuStyle(.button)
            Button {
                if let chosen { askToDelete(chosen) }
            } label: {
                ZStack {
                    // As high as the plus beside it.
                    Image(systemName: "plus").hidden()
                    Label(.photosDelete, systemImage: "minus").labelStyle(.iconOnly)
                }
            }
            .disabled(chosen == nil)
            .accessibilityHint(chosen == nil ? Text(reason) : Text(verbatim: ""))
            .accessibilityIdentifier("delete-photo")
            Button {
                book.open(.photosOfCheese(cheese))
            } label: {
                Text(.photosShowAll).font(theme.fonts.caption).lineLimit(1)
            }
            .disabled(photoCount == 0)
            .accessibilityLabel(Text(.photosShowAllSpoken(photoCount)))
            .accessibilityIdentifier("show-all-photos")
        }
        .buttonStyle(PillButtonStyle())
    }

    private var reason: LocalizedStringResource {
        photoCount == 0 ? .pagePhotosNone : .photosChooseToDelete
    }
}

/// Why minus is disabled, and with no photos Show all too.
private struct MinusReason: View {
    let hasPhotos: Bool
    let hasChoice: Bool

    var body: some View {
        if !hasPhotos {
            Text(.pagePhotosNone).quietText()
        } else if !hasChoice {
            Text(.photosChooseToDelete).quietText()
        }
    }
}

/// The credit of a photo that came with the app, under its picture.
private struct CreditLine: View {
    let photo: Photo?

    var body: some View {
        if let credit = photo?.starterCredit {
            Text(verbatim: credit).quietText().accessibilityIdentifier("photo-credit")
        }
    }
}
