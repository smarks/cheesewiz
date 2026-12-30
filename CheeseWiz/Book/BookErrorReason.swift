import CheeseWizCore
import Foundation

// Neither switch has a default, so a new case does not compile until it has its sentence.

extension BookError {
    var reason: LocalizedStringResource {
        switch self {
        case .emptyName: .reasonEmptyName
        case .notInBook(let absence): absence.reason
        case .notInDeleted: .reasonNotInDeleted
        case .photoNotInGallery: .reasonPhotoNotInGallery
        case .notAMakeRecipe: .reasonNotAMakeRecipe
        case .batchesFollowRecipe(let count): .reasonBatchesFollowRecipe(count)
        case .notOfOneKind: .reasonNotOfOneKind
        case .kindHasNoPlaces: .reasonKindHasNoPlaces
        case .placeOutOfRange: .reasonPlaceOutOfRange
        }
    }
}

extension Absence {
    var reason: LocalizedStringResource {
        switch self {
        case .removed: .reasonRemoved
        case .folded: .reasonFolded
        case .setAside: .reasonSetAside
        case .notArrived: .reasonNotArrived
        case .destroyed: .reasonDestroyed
        case .anotherContext: .reasonAnotherBook
        }
    }
}
