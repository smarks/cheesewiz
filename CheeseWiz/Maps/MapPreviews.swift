#if DEBUG
    import CheeseWizCore
    import SwiftUI

    #Preview("A region, in the small frame") {
        RegionMap(regions: Array(starterRegions.prefix(1)), unplaced: [])
            .frame(width: 180, height: 220)
    }

    #Preview("Regions, and one with no place") {
        RegionMap(
            regions: Array(starterRegions.prefix(3)),
            unplaced: starterRegions.suffix(1).map(\.name)
        )
        .padding()
    }

    #Preview("Regions too far apart for one map") {
        RegionMap(regions: starterRegions, unplaced: []).padding()
    }

    #Preview("Regions, at the largest text size") {
        RegionMap(
            regions: Array(starterRegions.prefix(2)),
            unplaced: starterRegions.suffix(1).map(\.name)
        )
        .padding()
        .dynamicTypeSize(.accessibility5)
    }

    #Preview("No region") {
        RegionMap(regions: [], unplaced: []).padding()
    }

    #Preview("Atlas") {
        AtlasMap(
            pins: starterAtlas.pins,
            unplaced: starterAtlas.unplaced,
            cheesesWithoutRegion: starterAtlas.cheesesWithoutRegion
        ) { _ in }
    }

    #Preview("Atlas, dark, with cheeses it cannot pin") {
        AtlasMap(
            pins: starterAtlas.pins,
            unplaced: starterRegions.suffix(1).map(\.name),
            cheesesWithoutRegion: 3
        ) { _ in }
        .preferredColorScheme(.dark)
    }

    #Preview("Atlas with nothing to show") {
        AtlasMap(pins: [], unplaced: [], cheesesWithoutRegion: 0) { _ in }
    }

    @MainActor private var starterRegions: [MappedRegion] { starterAtlas.pins.map(\.region) }

    /// The starter set, in a book of its own that is kept in memory. A preview has nobody
    /// to tell of an error, so one stops it.
    @MainActor private let starterAtlas: Atlas = {
        do {
            let book = Book(container: try BookContainer.make(at: .inMemory, sync: .off))
            try book.seed(StarterContent(set: .bundled(), photos: .none))
            let contents = try book.snapshot()
            let kinds = try AttributeKinds.bundled().all.filter(\.geocodes)
            return Atlas(try kinds.flatMap { try contents.contents(groupedBy: .kind($0)) })
        } catch {
            fatalError(String(describing: error))
        }
    }()
#endif
