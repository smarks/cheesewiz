#if DEBUG
    import CheeseWizCore
    import Foundation

    /// One cheese of `FixtureBook.json`, which project.yml keeps out of a release build.
    struct FixtureCheese: Decodable {
        let name: String
        let about: String
        /// Names of values and tags, by the key of their kind.
        let values: [String: [String]]
        /// The stars of each tasting, the latest first; null for one not rated.
        let tastings: [Int?]
        let batchCount: Int
        /// Names of recipes, by their kind.
        let recipes: [String: [String]]

        static func addAll(to book: Book) throws {
            let name = "FixtureBook.json"  // not displayed
            guard let file = Bundle.main.url(forResource: name, withExtension: nil) else {
                throw FixtureBookError.noFile(name)
            }
            let cheeses = try JSONDecoder().decode([FixtureCheese].self, from: Data(contentsOf: file))
            let kinds = try AttributeKinds.bundled()
            for cheese in cheeses { try cheese.add(to: book, kinds: kinds) }
        }

        private func add(to book: Book, kinds: AttributeKinds) throws {
            let cheese = book.addCheese(named: name)
            cheese.changeAbout(to: about)
            for kind in kinds.all {
                for valueName in values[kind.key] ?? [] {
                    try book.tick(book.value(ofKind: kind, named: valueName), on: cheese)
                }
            }
            for (daysAgo, stars) in tastings.enumerated() {
                let date = Date.now.addingTimeInterval(-86_400 * Double(daysAgo))
                try book.addTasting(to: cheese, on: date).rating = stars.flatMap(StarRating.init(rawValue:))
            }
            for _ in 0..<batchCount { try book.addBatch(to: cheese) }
            for kind in RecipeKind.allCases {
                for recipeName in recipes[kind.rawValue] ?? [] {
                    try book.addRecipe(named: recipeName, kind: kind, for: cheese)
                }
            }
        }
    }
#endif
