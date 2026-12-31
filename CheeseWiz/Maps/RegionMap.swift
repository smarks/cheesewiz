import CheeseWizCore
import SwiftUI

/// The map of a cheese's page: a pin with its name for each of the cheese's regions, Show
/// in Maps, and the names of the regions the map has no place for.
///
/// It fills the height it is offered, and asked what height it would like, answers with
/// the least that holds a map and its words. Where it is offered less, a still map goes on
/// beyond its frame, and one the reader can move scrolls. (Being in a scroll view also keeps
/// that map from going on under the bars of the screen: see `AtlasMap`.)
struct RegionMap: View {
    let regions: [MappedRegion]
    let unplaced: [String]
    /// Whether the map stays where it is, so that a drag on it scrolls the page it is on.
    var isStill = false
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var framing = MapFraming()
    @State private var mapsDidNotOpen = false
    // What the arrangement is decided from. None of the three follows from the arrangement:
    // the size is the one offered, and the texts measured are the same whatever is decided.
    @State private var size = CGSize.zero
    @State private var longestUnder: CGFloat = 0
    @State private var sizesOfNames: [UUID: CGSize] = [:]

    var body: some View {
        Group {
            if isStill {
                column(filling: nil)
            } else {
                ScrollView { column(filling: size.height) }
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
        .background {
            // Not before the map has a width: a name with none has a line for each letter, and
            // the map would for a moment be as high as such a name needs.
            if namesPins, size.width > 0 { measuredNames }
        }
        .onChange(of: regions) { mapsDidNotOpen = false }
    }

    /// At the largest text sizes a name is as large as a small map, so the names stand
    /// under the map and not on it.
    private var namesPins: Bool { !typeSize.isAccessibilitySize }

    private func column(filling height: CGFloat?) -> some View {
        let tallestName = regions.compactMap { sizesOfNames[$0.id]?.height }.max() ?? 0
        let arrangement = MapArrangement(
            of: regions,
            in: size,
            tallestName: namesPins ? tallestName : nil,
            longestUnder: longestUnder
        )
        let gap = theme.spacing.gap
        let map = FramedMap(
            regions: regions,
            framing: $framing,
            held: arrangement.held,
            insets: arrangement.insets,
            sizesOfNames: namesPins ? sizesOfNames : nil,
            isStill: isStill
        )
        return MapColumn(arrangement: arrangement, gap: gap, height: height) {
            map.clipShape(.rect(cornerRadius: theme.shapes.cornerRadius))
            let held = regions.filter { !arrangement.leftOut.contains($0) }
            under(
                tooFar: arrangement.leftOut,
                closeTogether: MappedRegion.closeTogether(held),
                named: map.regionsInSight
            )
            // The same at its longest, unseen, for its height.
            under(
                tooFar: regions,
                closeTogether: MappedRegion.closeTogether(regions),
                named: regions
            )
                .hidden()
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { longestUnder = $0 + gap }
        }
    }

    /// The names as they stand on the map, unseen, for their sizes.
    private var measuredNames: some View {
        ZStack {
            ForEach(regions) { region in
                RegionName(name: region.name)
                    .onGeometryChange(for: CGSize.self, of: \.size) { sizesOfNames[region.id] = $0 }
                    .frame(width: MapFraming.widestName(onMapOfWidth: size.width))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .hidden()
    }

    /// All that is under the map.
    /// - Parameters:
    ///   - tooFar: The regions the map leaves out.
    ///   - closeTogether: The regions whose joined pin never parts, by spot. Such a pin has
    ///     a number and no name.
    ///   - named: The regions whose pins are in sight, for a map whose pins carry no names.
    private func under(
        tooFar: [MappedRegion], closeTogether: [[MappedRegion]], named: [MappedRegion]
    ) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            if !namesPins, !regions.isEmpty {
                // As high as the names of all the regions, so that the map is as high
                // whatever part of it is in sight.
                ZStack(alignment: .topLeading) {
                    names(of: regions).hidden()
                    names(of: named)
                }
                // The map is read as the names of all its regions.
                .accessibilityHidden(true)
            }
            ShowInMaps(regions: regions, didNotOpen: $mapsDidNotOpen)
            // Where the pins carry no names, all the names stand above already.
            MapNotes(notes: notes(leftOut: tooFar, closeTogether: namesPins ? closeTogether : []))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func names(of regions: [MappedRegion]) -> some View {
        Text(regions.map(\.name).inOneLine)
            .font(theme.fonts.caption)
            .foregroundStyle(theme.colors.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// What is true of the map now. With no region to show, one of these says why the
    /// button above them is disabled.
    func notes(
        leftOut: [MappedRegion], closeTogether: [[MappedRegion]] = []
    ) -> [LocalizedStringResource] {
        var notes: [LocalizedStringResource] = []
        if mapsDidNotOpen { notes.append(.mapMapsNotOpened) }
        notes += closeTogether.map { .mapCloseTogether($0.map(\.name).inOneLine) }
        notes += MapNotes.missing(leftOut: leftOut, unplaced: unplaced)
        if regions.isEmpty, unplaced.isEmpty { notes.append(.pageMapNone) }
        return notes
    }
}

/// Disabled with no region to show, which the notes under it explain.
struct ShowInMaps: View {
    let regions: [MappedRegion]
    @Binding var didNotOpen: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        let request = MapsRequest(showing: regions)
        Button {
            didNotOpen = request?.open() == false
        } label: {
            Text(.mapShowInMaps).font(theme.fonts.body).foregroundStyle(theme.colors.accent)
        }
        // The automatic style takes the ink of the page, enabled or not.
        .buttonStyle(.plain)
        .disabled(request == nil)
        .accessibilityIdentifier("show-in-maps")
    }
}

/// The map, with all that is under it, and under that again the same at its longest, which
/// is measured and not seen. The map gets the height that `arrangement` decides.
private struct MapColumn: Layout {
    let arrangement: MapArrangement
    let gap: CGFloat
    /// The height to fill where none is offered: that of the scroll view it is in.
    let height: CGFloat?

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        // A map has no width of its own.
        let width = proposal.width ?? 300
        if let offered = proposal.height { return CGSize(width: width, height: offered) }
        let under = heightUnder(subviews[1], width: width)
        let needed = arrangement.neededHeight(under: under)
        if let height { return CGSize(width: width, height: max(height, needed)) }
        let longest = heightUnder(subviews[2], width: width)
        let ideal = arrangement.idealHeight(under: under, longestUnder: longest)
        return CGSize(width: width, height: ideal)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let under = heightUnder(subviews[1], width: bounds.width)
        let mapHeight = arrangement.mapHeight(inHeight: bounds.height, under: under)
        subviews[0].place(
            at: bounds.origin,
            proposal: ProposedViewSize(width: bounds.width, height: mapHeight)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + mapHeight + gap),
            proposal: ProposedViewSize(width: bounds.width, height: under - gap)
        )
        subviews[2].place(
            at: bounds.origin,
            proposal: ProposedViewSize(width: bounds.width, height: nil)
        )
    }

    /// With the space between it and the map.
    private func heightUnder(_ words: LayoutSubview, width: CGFloat) -> CGFloat {
        gap + words.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
    }
}
