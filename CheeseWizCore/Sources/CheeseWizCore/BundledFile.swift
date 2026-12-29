import Foundation

/// A file that ships inside this package: the attribute kinds, the starter cheeses, and
/// the starter photos with their list.
enum BundledFile {
    static func data(named name: String) throws -> Data {
        guard let file = Bundle.module.url(forResource: name, withExtension: nil) else {
            throw BundledFileError.notFound(name)
        }
        return try Data(contentsOf: file)
    }
}

public enum BundledFileError: Error, Equatable {
    case notFound(String)
}
