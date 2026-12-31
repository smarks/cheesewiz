import CheeseWizCore
import Foundation

/// How the reader has Contents arranged. It stays so while the app runs.
struct ContentsArrangement: Equatable {
    enum Layout: CaseIterable {
        case list
        case atlas
    }

    var layout = Layout.list
    var grouping = ContentsGrouping.alphabetical
    var filter = ContentsFilter.all
    /// What the reader looks for in Contents, as it was typed.
    var query = ""
}

extension OpenBook {
    /// Opens Contents arranged for what the reader asked to see there.
    func openContents(
        arranged arrangement: ContentsArrangement, at heading: ContentsHeading? = nil
    ) {
        openContents()
        contents = arrangement
        headingToOpenAt = heading
    }

    /// Opens Contents grouped by the value's kind, at the value. Every cheese is shown, or
    /// the heading might not be there.
    func openContents(at value: AttributeValue) {
        // Pages show only values of the kinds this version knows.
        guard let kind = kinds.kind(forKey: value.kindKey) else { return openContents() }
        openContents(arranged: ContentsArrangement(grouping: .kind(kind)), at: .value(value))
    }

    /// The names of a cheese's regions, for under its name in a list.
    func regionNames(of row: ContentsRow) -> [String] {
        kinds.all.filter(\.geocodes).flatMap { row.values(ofKind: $0) }.map(\.name)
    }

    func regions(of cheese: Cheese) -> [AttributeValue] {
        snapshot.values(tickedOn: cheese).filter { value in
            kinds.kind(forKey: value.kindKey)?.geocodes == true
        }
    }

    /// An empty book has nothing to put on a map.
    var contentsLayout: ContentsArrangement.Layout {
        snapshot.cheeses.isEmpty ? .list : contents.layout
    }

    var contentsListing: Result<ContentsListing, Trouble> {
        contentsListing(groupedBy: contents.grouping)
    }

    private func contentsListing(
        groupedBy grouping: ContentsGrouping
    ) -> Result<ContentsListing, Trouble> {
        // An empty book has no field that would show what its recipes are narrowed by.
        let query = snapshot.cheeses.isEmpty ? "" : contents.query.asQuery
        return reading.contents(groupedBy: grouping, showing: contents.filter, matching: query)
    }

    /// The regions of the cheeses that Contents shows, each with its cheeses.
    var atlas: Result<Atlas, Trouble> {
        Result { () throws(Trouble) in
            var groups: [ContentsGroup] = []
            for kind in kinds.all where kind.geocodes {
                groups += try contentsListing(groupedBy: .kind(kind)).get().groups
            }
            return Atlas(groups)
        }
    }
}

extension ContentsArrangement.Layout {
    var title: LocalizedStringResource {
        switch self {
        case .list: .contentsList
        case .atlas: .contentsAtlas
        }
    }
}

extension ContentsGrouping {
    /// Every way to arrange the list, in the order the reader has them to choose from.
    static func all(of kinds: AttributeKinds) -> [ContentsGrouping] {
        [.alphabetical, .rating] + kinds.all.map(ContentsGrouping.kind)
    }

    var title: LocalizedStringResource {
        switch self {
        case .alphabetical: .contentsGroupAlphabetical
        case .kind(let kind) where kind.entry == .typed: .contentsGroupTag
        case .kind(let kind): kind.label
        case .rating: .contentsGroupRating
        }
    }

    /// The words of a heading in Contents arranged this way.
    func title(of heading: ContentsHeading) -> String {
        switch (heading, self) {
        case (.letter(let letter), _): letter
        case (.value(let value), _): value.name
        // No average is above it, so it has no half star to go with it.
        case (.stars(StarRating.five.rawValue), _): String(localized: .contentsHeadingStarsAll)
        case (.stars(let stars), _): String(localized: .contentsHeadingStars(stars))
        case (.unrated, _): String(localized: .contentsHeadingUnrated)
        case (.none, .alphabetical): String(localized: .contentsHeadingOther)
        case (.none, .kind(let kind)):
            String(localized: .contentsHeadingNoValue(kind.labelInASentence))
        case (.none, .rating): String(localized: .contentsHeadingUntasted)
        }
    }
}

extension ContentsFilter {
    var title: LocalizedStringResource {
        switch self {
        case .all: .contentsShowAll
        case .tasted: .contentsShowTasted
        case .made: .contentsShowMade
        case .notYetTried: .contentsShowUntried
        }
    }

    /// What Contents says when it shows no cheese. Nil where only an empty book shows none.
    var emptyWords: LocalizedStringResource? {
        switch self {
        case .all: nil
        case .tasted: .contentsNoneTasted
        case .made: .contentsNoneMade
        case .notYetTried: .contentsNoneUntried
        }
    }
}

extension AttributeKind {
    var labelInASentence: String {
        String(localized: label).localizedLowercase
    }
}
