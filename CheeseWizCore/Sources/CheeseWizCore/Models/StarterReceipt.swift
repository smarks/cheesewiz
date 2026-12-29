import Foundation
import SwiftData

/// A note that the book has received one version of the starter cheeses, so that no device
/// seeds that version again.
@Model
final class StarterReceipt: BookRecord {
    private(set) var recordIdentifier: UUID = UnsetValue.identifier
    private(set) var createdDate: Date = UnsetValue.date

    private(set) var starterVersion: Int = 0

    init(starterVersion: Int, recordIdentifier: UUID = UUID(), createdDate: Date = .now) {
        self.recordIdentifier = recordIdentifier
        self.createdDate = createdDate
        self.starterVersion = starterVersion
    }
}
