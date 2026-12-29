import Foundation
import SwiftData

/// Stands in for the real models until phase 1 of docs/plan.md replaces it. It is here
/// to prove that `swift test` can save and fetch a SwiftData model.
@Model
final class PlaceholderRecord {
    var name: String = ""

    init(name: String) {
        self.name = name
    }
}
