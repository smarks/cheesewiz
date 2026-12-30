import CheeseWizCore
import MapKit
import SwiftUI

/// A map with a pin on each region, or one with a count where pins would touch. `framing`
/// decides what is in sight, and says which regions are too far away to be: whoever shows
/// the map names those beside it.
struct FramedMap: View {
    let regions: [MappedRegion]
    @Binding var framing: MapFraming
    /// The regions the map opens on, where its owner decides them. Otherwise as many as fit.
    var held: [MappedRegion]?
    /// How far the pins the map opens on are kept from its edges.
    var insets = MapInsets.pins
    /// The size of each region's name, where the pins carry their names.
    var sizesOfNames: [UUID: CGSize]?
    /// Whether the reader cannot move the map. On a page that scrolls, a map that moves
    /// takes the drags that are meant for the page. Its pins can be pressed all the same.
    var isStill = false
    /// The regions whose pin is chosen, where pins can be.
    var choice: Binding<Set<UUID>>?
    @State private var position = MapCameraPosition.automatic
    @Environment(\.theme) private var theme

    var body: some View {
        let framing = told
        let pins = framing.pins
        Map(
            position: sent,
            interactionModes: isStill ? [] : [.pan, .zoom],
            selection: selection(among: pins.map(\.group))
        ) {
            ForEach(pins) { pin in
                let regions = pin.group.regions
                Annotation(regions.map(\.name).inOneLine, coordinate: pin.group.coordinate) {
                    RegionPin(
                        count: regions.count,
                        name: pin.name.map { (regions[0].name, $0) },
                        widestName: framing.widestName,
                        isChosen: isChosen(pin.group)
                    )
                }
                .tag(pin.id)
            }
            // The pin shows the name itself, in the theme's font and at the reader's size.
            .annotationTitles(.hidden)
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls {}
        // Read as its regions, and not as every town and river it shows. Where pins can be
        // chosen a list beside the map does the same, and where there are none a note does.
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(Text(.mapOfRegions(regions.map(\.name).inOneLine)))
        .accessibilityIdentifier("region-map")
        .accessibilityHidden(regions.isEmpty || choice != nil)
        .overlay(alignment: .topLeading) {
            if framing.canShowAll { showAllButton }
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { size in update { $0.resize(to: size) } }
        .onChange(of: regions, initial: true) { update { $0.pin(regions) } }
        .onChange(of: isStill, initial: true) { update { $0.hold(still: isStill) } }
        .onChange(of: choice?.wrappedValue) { _, chosen in
            if let region = regions.first(where: { chosen?.contains($0.id) == true }) {
                update { $0.bringIntoSight(region) }
            }
        }
        .onMapCameraChange { camera in
            update { $0.rest(showing: camera.rect, movedByReader: position.positionedByUser) }
        }
    }

    /// The regions whose own pins would be in sight, for an owner that names them in words.
    var regionsInSight: [MappedRegion] { told.regionsInSight }

    /// The framing, told how the owner now wants the regions shown. A page decides that
    /// several times while it is laid out, and what a view is told between two drawings
    /// can come late or not at all when it goes through a state. So it is told here, each
    /// time the map is drawn or anything happens to it.
    private var told: MapFraming {
        var told = framing
        told.frame(holding: held, insets: insets, sizesOfNames: sizesOfNames)
        return told
    }

    /// Where the map is: where the reader has it, and otherwise where it has to be now.
    private var sent: Binding<MapCameraPosition> {
        Binding {
            position.positionedByUser ? position : told.position ?? position
        } set: {
            position = $0
        }
    }

    /// Whatever happens to the map, it is then sent where it has to be.
    private func update(_ change: (inout MapFraming) -> Void) {
        var told = told
        change(&told)
        framing = told
        if let wanted = told.position, wanted != position { position = wanted }
    }

    // MARK: Choosing pins

    private func isChosen(_ pin: PinGroup) -> Bool {
        choice?.wrappedValue.isDisjoint(with: pin.id) == false
    }

    private func selection(among pins: [PinGroup]) -> Binding<PinGroup.ID?> {
        Binding {
            pins.first(where: isChosen)?.id
        } set: { identifier in
            press(pins.first { $0.id == identifier })
        }
    }

    /// Nil is the map itself, away from every pin.
    private func press(_ pin: PinGroup?) {
        guard let pin else {
            choice?.wrappedValue = []
            return
        }
        var isParted = false
        update { isParted = $0.part(pin) }
        choice?.wrappedValue = isParted ? [] : Set(pin.id)
    }

    // MARK: Showing all of it

    private var showAllButton: some View {
        Button {
            update { $0.showAll() }
        } label: {
            // A small map would be covered by the words. Measured by their height too, they
            // never fit in an overlay that comes and goes.
            ViewThatFits(in: .horizontal) {
                Text(.mapShowAll).lineLimit(1)
                Image(systemName: "map")
            }
            .font(theme.fonts.caption)
            .foregroundStyle(theme.colors.accent)
            .padding(theme.spacing.gap)
            .background(theme.colors.paper)
            .clipShape(.rect(cornerRadius: theme.shapes.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(.mapShowAll))
        .accessibilityIdentifier("show-all-regions")
        .padding(theme.spacing.gap)
        // It lies on the map, in the part of it that is kept free of pins and names. Text
        // of any size would go beyond that part.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// A pin in the theme's colors, its middle on the point it marks. One that stands for
/// several regions shows how many. A name stands where `MapFraming` found a place for it.
private struct RegionPin: View {
    let count: Int
    let name: (text: String, offset: CGSize)?
    let widestName: CGFloat
    let isChosen: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        let ground = isChosen ? theme.colors.paper : theme.colors.accent
        let mark = isChosen ? theme.colors.accent : theme.colors.paper
        ZStack {
            Circle().fill(ground)
            Circle().strokeBorder(mark, lineWidth: 2)
            if count > 1 {
                Text(count, format: .number)
                    .font(theme.fonts.caption)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, 4)
            } else {
                Image(systemName: "mappin").font(theme.fonts.caption)
            }
        }
        .foregroundStyle(mark)
        .frame(width: FittedRegions.pinSize, height: FittedRegions.pinSize)
        // Only the name grows with the reader's text: large pins would hide the map.
        .dynamicTypeSize(.large)
        .overlay {
            if let name {
                RegionName(name: name.text)
                    .frame(width: widestName)
                    .fixedSize(horizontal: false, vertical: true)
                    .offset(name.offset)
            }
        }
    }
}

/// The name of a pin: on one line, or on several where the width it is offered is less.
struct RegionName: View {
    let name: String
    @Environment(\.theme) private var theme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(name).lineLimit(1)
            Text(name).multilineTextAlignment(.center)
        }
        .font(theme.fonts.caption)
        .foregroundStyle(theme.colors.chipInk)
        .padding(.horizontal, theme.spacing.gap)
        // A theme's chip can be clear in part, and is made to be read on paper.
        .background(theme.colors.chipFill)
        .background(theme.colors.paper)
        .clipShape(.rect(cornerRadius: theme.shapes.cornerRadius))
    }
}

/// What a map has to say in words, beside it. Each stays for as long as it is true.
struct MapNotes: View {
    let notes: [LocalizedStringResource]
    @Environment(\.theme) private var theme

    var body: some View {
        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
            Text(note)
                .font(theme.fonts.caption)
                .foregroundStyle(theme.colors.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The regions that are not on the map, by the reason: too far from the others to be
    /// in sight with them, or never found.
    static func missing(leftOut: [MappedRegion], unplaced: [String]) -> [LocalizedStringResource] {
        var notes: [LocalizedStringResource] = []
        if !leftOut.isEmpty { notes.append(.mapTooFar(leftOut.map(\.name).inOneLine)) }
        if !unplaced.isEmpty { notes.append(.mapUnplaced(unplaced.inOneLine)) }
        return notes
    }
}
