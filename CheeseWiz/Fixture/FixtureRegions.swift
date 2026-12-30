#if DEBUG
    import CheeseWizCore

    /// The two cheeses of `FixtureBook.regions`.
    enum FixtureRegions {
        private static let regions: [(cheese: String, name: String, place: (Double, Double, Double))] = [
            ("Alpine wheel", "Savoie, France", (45.5, 6.4, 167_000)),  // not displayed
            ("Alpine wheel", "Mexico", (23.5, -102.5, 3_288_000)),  // not displayed
            ("Alpine wheel", "Tasmania, Australia", (-42.0, 146.6, 400_000)),  // not displayed
            ("Cave blue", "Aveyron, France", (43.98, 2.99, 150_000)),  // not displayed
            ("Cave blue", "Roquefort, France", (43.97, 2.99, 1_000)),  // not displayed
        ]

        static func add(to book: Book) throws {
            guard let kind = try AttributeKinds.bundled().all.first(where: \.geocodes) else { return }
            var cheeses: [String: Cheese] = [:]
            for region in regions {
                let cheese = cheeses[region.cheese] ?? book.addCheese(named: region.cheese)
                cheeses[region.cheese] = cheese
                let value = try book.value(ofKind: kind, named: region.name)
                let (latitude, longitude, span) = region.place
                try book.setPlace(
                    RegionPlace(latitude: latitude, longitude: longitude, spanMeters: span),
                    of: value
                )
                try book.tick(value, on: cheese)
            }
        }
    }
#endif
