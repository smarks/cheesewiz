#if DEBUG
    import CheeseWizCore

    /// The tastings of one starter cheese in `FixtureRatings.json`: the book of a reader of
    /// some months, for looking at Home.
    struct FixtureRatings: Decodable {
        let cheese: String
        /// When the latest tasting was. The others are nine days apart.
        let daysAgo: Int
        /// The stars of each tasting, the latest first; null for one not rated.
        let stars: [Int?]
        /// Of the latest tasting.
        let notes: String
        let isMade: Bool

        static func addAll(to book: Book) throws {
            let ratings: [FixtureRatings] = try FixtureBook.file("FixtureRatings.json")  // not displayed
            try book.seed(StarterContent(set: .bundled(), photos: .bundled()))
            let cheeses = try book.snapshot().cheeses
            for rated in ratings {
                guard let cheese = cheeses.first(where: { $0.name == rated.cheese }) else {
                    throw FixtureBookError.noCheese(rated.cheese)
                }
                try rated.add(to: cheese, in: book)
            }
        }

        private func add(to cheese: Cheese, in book: Book) throws {
            for (index, stars) in stars.enumerated() {
                let day = Day.today.advanced(by: -daysAgo - 9 * index)
                let tasting = try book.addTasting(to: cheese, on: day)
                tasting.rating = stars.flatMap(StarRating.init(rawValue:))
                if index == 0 { tasting.notes = notes }
            }
            if isMade { try book.addBatch(to: cheese) }
        }
    }
#endif
