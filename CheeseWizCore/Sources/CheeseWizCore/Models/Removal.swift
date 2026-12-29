import Foundation
import SwiftData

/// The record of one removal, or of one restore. Removals are only ever added: none is
/// edited and none is destroyed, so two devices cannot conflict over one. For any target
/// the latest decides.
@Model
final class Removal: BookRecord {
    private(set) var recordIdentifier: UUID = UnsetValue.identifier
    /// When the removal or restore was made. A removal is never edited, so the date it
    /// carries is the date it was created, and the two are one stored value.
    private(set) var createdDate: Date = UnsetValue.date

    /// A `RemovalTarget` in its stored form.
    private(set) var target: String = ""
    /// The stored key of a `RemovalAction`. Text, so that an action added by a later
    /// version of the app survives a visit to this one.
    private(set) var actionKey: String = ""

    init(
        target: RemovalTarget,
        action: RemovalAction,
        recordIdentifier: UUID = UUID(),
        createdDate: Date = .now
    ) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        self.target = target.storedForm
        self.actionKey = action.storedKey
    }

    var action: RemovalAction { RemovalAction(storedKey: actionKey) }
}

enum RemovalAction: Hashable, Sendable {
    case remove
    /// Undoes the removals of its target that came before it.
    case restore
    /// An action written by a later version of the app, kept by its stored word. It is
    /// not read as a removal: what that version did may be neither a deletion nor one
    /// that this version could safely finish. While it is the latest for its target, the
    /// target is set aside: hidden, kept out of Deleted, and not destroyed by itself. The
    /// one exception is a photo, which goes with whatever it is on when the reader has
    /// that destroyed.
    case unknown(String)

    init(storedKey: String) {
        switch storedKey {
        case Self.removeKey: self = .remove
        case Self.restoreKey: self = .restore
        default: self = .unknown(storedKey)
        }
    }

    /// The word a `Removal` stores. The two known words are synced, so fixed for good.
    var storedKey: String {
        switch self {
        case .remove: Self.removeKey
        case .restore: Self.restoreKey
        case .unknown(let word): word
        }
    }

    private static let removeKey = "remove"
    private static let restoreKey = "restore"
}
