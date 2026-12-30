import Foundation

/// The page last read on this device, by its cheese's record identifier.
struct LastPageRead {
    let defaults: UserDefaults

    var identifier: UUID? {
        get { defaults.string(forKey: Self.key).flatMap(UUID.init(uuidString:)) }
        nonmutating set { defaults.set(newValue?.uuidString, forKey: Self.key) }
    }

    private static let key = "lastPageRead"  // not displayed
}
