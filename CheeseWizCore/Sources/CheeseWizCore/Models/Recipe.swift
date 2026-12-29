import Foundation
import SwiftData

/// A recipe: a dish that uses cheese, or the making of one. It can belong to several
/// cheeses or to none.
///
/// Whether the recipe is in Deleted is not stored here; the latest `Removal` naming it says.
@Model
public final class Recipe: Removable {
    public private(set) var recordIdentifier: UUID = UnsetValue.identifier
    public private(set) var createdDate: Date = UnsetValue.date

    public private(set) var name: String = ""
    /// The raw value of a `RecipeKind`. Stored as text so that a kind added by a later
    /// version of the app survives a visit to this one.
    private(set) var kindKey: String = ""
    public private(set) var ingredients: String = ""
    public private(set) var steps: String = ""
    /// When the name, kind, ingredients or steps last changed.
    public private(set) var modifiedDate: Date = UnsetValue.date

    /// The other side of `Cheese.recipes`, where the links are made. Like the other
    /// relationships here it is every linked record, whatever the removals say of it; a
    /// screen asks a `BookSnapshot`.
    private(set) var cheeses: [Cheese]? = []

    @Relationship(deleteRule: .cascade, inverse: \Photo.recipe)
    private(set) var photos: [Photo]? = []

    /// The identifier of the recipe's default picture; see `Cheese.defaultPhotoIdentifier`.
    var defaultPhotoIdentifier: UUID?

    /// The batches made by following this recipe.
    @Relationship(deleteRule: .nullify, inverse: \Batch.recipe)
    private(set) var batches: [Batch]? = []

    init(
        name: String,
        kind: RecipeKind,
        recordIdentifier: UUID = UUID(),
        createdDate: Date = .now
    ) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        self.name = name
        self.kindKey = kind.rawValue
        self.modifiedDate = createdDate
    }

    /// No recipe ships with the starter cheeses, so a recipe is always named by its
    /// record identifier.
    var starterKey: String? { nil }

    /// Nil when a later version of the app wrote a kind this one does not know.
    public var kind: RecipeKind? { RecipeKind(rawValue: kindKey) }

    public func rename(to newName: String, at date: Date = .now) {
        change(\.name, to: newName, at: date)
    }

    /// The app changes a kind through `Book`, which knows whether batches follow the
    /// recipe.
    func changeKind(to newKind: RecipeKind, at date: Date = .now) {
        change(\.kindKey, to: newKind.rawValue, at: date)
    }

    public func changeIngredients(to newIngredients: String, at date: Date = .now) {
        change(\.ingredients, to: newIngredients, at: date)
    }

    public func changeSteps(to newSteps: String, at date: Date = .now) {
        change(\.steps, to: newSteps, at: date)
    }

    private func change(
        _ field: ReferenceWritableKeyPath<Recipe, String>,
        to newValue: String,
        at date: Date
    ) {
        // A text field sets its value again without a change; that is not an edit.
        guard newValue != self[keyPath: field] else { return }
        self[keyPath: field] = newValue
        modifiedDate = date
    }
}

public enum RecipeKind: String, CaseIterable, Sendable {
    /// A dish that uses the cheese.
    case dish
    /// A cheesemaking recipe.
    case make
}
