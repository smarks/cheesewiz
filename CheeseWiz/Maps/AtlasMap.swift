import CheeseWizCore
import SwiftUI

/// The Atlas: a pin for each region with cheeses to show, and beside the map the same
/// regions as a list. Choosing a region, by its pin or in the list, shows its cheeses
/// there, and choosing one of those hands its record identifier to `choose`. Above the
/// list stands what the map has no pin for.
///
/// The list does all that a pin does, so the map itself is not read aloud.
struct AtlasMap: View {
    let pins: [AtlasPin]
    /// The names of the regions that have cheeses to show and no place on the map.
    let unplaced: [String]
    /// How many of the cheeses to show have no region at all.
    let cheesesWithoutRegion: Int
    let choose: (UUID) -> Void
    @Environment(\.theme) private var theme
    @State private var framing = MapFraming()
    /// More than one only where several regions lie on one spot, and share a pin.
    @State private var chosen: Set<UUID> = []
    @State private var width: CGFloat = 0
    @ScaledMetric private var listWidth: CGFloat = 260

    var body: some View {
        // Side by side where the map keeps the larger part, or else one above the other.
        let isWide = width >= 2 * listWidth
        let layout =
            isWide
            ? AnyLayout(HStackLayout(spacing: 0))
            : AnyLayout(VStackLayout(spacing: 0))
        layout {
            FramedMap(regions: regions, framing: $framing, choice: $chosen)
                // A map that touches the bars of the screen goes on under them. It is then
                // larger than its size says, and the pins at its edges are out of sight.
                .padding(1)
            list.frame(maxWidth: isWide ? listWidth : .infinity, maxHeight: .infinity)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }

    /// What the map is given to pin.
    var regions: [MappedRegion] { pins.map(\.region) }

    /// What is true of the map now.
    func notes(leftOut: [MappedRegion]) -> [LocalizedStringResource] {
        var notes: [LocalizedStringResource] = []
        if pins.isEmpty { notes.append(.atlasEmpty) }
        notes += MapNotes.missing(leftOut: leftOut, unplaced: unplaced)
        if cheesesWithoutRegion > 0 { notes.append(.atlasNoRegion(cheesesWithoutRegion)) }
        // Pins that touch are joined into one that shows how many they are, and the list
        // counts cheeses.
        if pins.count > 1 { notes.append(.atlasPinNumbers) }
        return notes
    }

    private var list: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.gap) {
                    MapNotes(notes: notes(leftOut: framing.leftOut))
                    ForEach(pins) { entry(for: $0).id($0.id) }
                }
                .font(theme.fonts.body)
                .foregroundStyle(theme.colors.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(theme.spacing.gap)
            }
            // A region chosen by its pin can be out of sight in the list.
            .onChange(of: chosen) {
                if let first = pins.first(where: { chosen.contains($0.id) }) {
                    reader.scrollTo(first.id)
                }
            }
        }
        .background(theme.colors.paper)
    }

    @ViewBuilder
    private func entry(for pin: AtlasPin) -> some View {
        let isChosen = chosen.contains(pin.id)
        VStack(alignment: .leading, spacing: theme.spacing.gap) {
            Button {
                chosen = isChosen ? chosen.subtracting([pin.id]) : [pin.id]
            } label: {
                // Side by side where both fit on one line.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(pin.region.name).lineLimit(1)
                        Spacer()
                        Text(.atlasCheeses(pin.cheeses.count)).lineLimit(1)
                    }
                    VStack(alignment: .leading) {
                        Text(pin.region.name)
                        Text(.atlasCheeses(pin.cheeses.count))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(isChosen ? theme.colors.chipInk : theme.colors.ink)
                .padding(theme.spacing.gap)
                .background {
                    if isChosen {
                        RoundedRectangle(cornerRadius: theme.shapes.cornerRadius)
                            .fill(theme.colors.chipFill)
                    }
                }
                .contentShape(.rect)
            }
            .accessibilityLabel(Text(pin.region.name))
            .accessibilityValue(Text(.atlasCheeses(pin.cheeses.count)))
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            if isChosen {
                ForEach(pin.cheeses) { cheese in
                    Button {
                        choose(cheese.id)
                    } label: {
                        name(of: cheese).foregroundStyle(theme.colors.accent)
                    }
                    .padding(.leading, 2 * theme.spacing.gap)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func name(of cheese: AtlasCheese) -> Text {
        cheese.name.isEmpty ? Text(.cheeseUnnamed) : Text(cheese.name)
    }
}
