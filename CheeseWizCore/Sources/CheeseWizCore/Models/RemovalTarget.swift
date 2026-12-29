import Foundation

/// What a `Removal` names.
enum RemovalTarget: Hashable, Sendable {
    /// A starter cheese, attribute value or photo. It covers every copy of it, including
    /// one that another device seeds later.
    case starter(StarterKey)
    /// A starter value ticked on a starter cheese.
    case starterTick(cheese: StarterKey, value: StarterKey)
    /// Anything else, by its record identifier.
    case record(UUID)

    /// The text a `Removal` stores. It is only ever built and compared, never read back
    /// into a target, so all it has to do is differ wherever two targets differ. The
    /// leading word keeps the three kinds apart, and two ticks stay apart because no
    /// `StarterKey` holds a slash.
    var storedForm: String {
        switch self {
        case .starter(let key):
            "starter:\(key.text)"
        case .starterTick(let cheese, let value):
            "tick:\(cheese.text)/\(value.text)"
        case .record(let identifier):
            "record:\(identifier.uuidString)"
        }
    }
}
