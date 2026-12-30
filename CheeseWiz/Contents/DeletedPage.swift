import CheeseWizCore
import Foundation

/// A cheese or a recipe in the Deleted list.
struct DeletedPage: Identifiable {
    enum Record {
        case cheese(Cheese)
        case recipe(Recipe)
    }

    let id: UUID
    let record: Record
    /// As it was when the book was read. The record may have been destroyed since, and is
    /// then not to be asked.
    let name: String

    var isRecipe: Bool {
        if case .recipe = record { true } else { false }
    }

    /// The cheeses and then the recipes, each A to Z.
    static func all(in snapshot: BookSnapshot) -> [DeletedPage] {
        snapshot.deletedCheeses.map {
            DeletedPage(id: $0.recordIdentifier, record: .cheese($0), name: $0.displayName)
        }
            + snapshot.deletedRecipes.map {
                DeletedPage(id: $0.recordIdentifier, record: .recipe($0), name: $0.displayName)
            }
    }
}

/// What the reader has asked to destroy and has yet to confirm.
enum PermanentDeletion {
    case page(DeletedPage)
    /// Everything in Deleted as this snapshot has it, which is what the reader saw when they
    /// asked. A page that comes into Deleted before they confirm is kept.
    case everything(BookSnapshot)
}

extension OpenBook {
    func restore(_ page: DeletedPage) {
        change { book in
            switch page.record {
            case .cheese(let cheese): try book.restore(cheese)
            case .recipe(let recipe): try book.restore(recipe)
            }
        }
    }

    /// For what the reader has confirmed. It cannot be undone.
    func carryOut(_ deletion: PermanentDeletion) {
        change { book in
            switch deletion {
            case .page(let page):
                switch page.record {
                case .cheese(let cheese): try book.deletePermanently(cheese)
                case .recipe(let recipe): try book.deletePermanently(recipe)
                }
            case .everything(let shown): try book.emptyDeleted(listedIn: shown)
            }
        }
    }
}
