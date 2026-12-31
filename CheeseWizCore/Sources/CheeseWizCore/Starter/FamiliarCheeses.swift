import Foundation

/// The starter cheeses most people have eaten, by their keys, as `FamiliarCheeses.json` lists
/// them. Home offers them while nothing is rated.
public struct FamiliarCheeses: Sendable {
    let keys: [StarterKey]

    /// The list that ships with the app.
    public static func bundled() throws -> FamiliarCheeses {
        let file = try BundledFile.data(named: "FamiliarCheeses.json")
        return FamiliarCheeses(keys: try JSONDecoder().decode([StarterKey].self, from: file))
    }
}
