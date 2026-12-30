#if DEBUG
    import CheeseWizCore
    import Foundation

    /// The map service of a fixture book: three places, and one it suggests but cannot
    /// find. It asks nothing of Apple's servers.
    struct FixturePlaceLookup: PlaceLookup {
        private static let places: [(title: String, subtitle: String, latitude: Double?)] = [
            ("Aosta Valley", "Italy", 45.7),  // not displayed
            ("Jura", "France", 46.7),  // not displayed
            ("Jura", "Switzerland", 47.35),  // not displayed
            ("Jurassic Coast", "England", nil),  // not displayed
        ]

        func suggestions(for typed: String) async throws -> [PlaceSuggestion] {
            Self.places.filter { $0.title.localizedStandardContains(typed) }
                .map { PlaceSuggestion(title: $0.title, subtitle: $0.subtitle) }
        }

        func place(for suggestion: PlaceSuggestion) async throws -> FoundPlace {
            let place = Self.places.first {
                ($0.title, $0.subtitle) == (suggestion.title, suggestion.subtitle)
            }
            guard let latitude = place?.latitude else { throw PlaceLookupError.notFound }
            return FoundPlace(
                name: suggestion.name,
                place: try RegionPlace(latitude: latitude, longitude: 6.5, spanMeters: 90_000)
            )
        }
    }
#endif
