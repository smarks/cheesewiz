import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

struct PlaceholderRecordTests {
    @Test func savedRecordIsFetchedByAnotherContext() throws {
        let container = try ModelContainer(
            for: PlaceholderRecord.self,
            configurations: ModelConfiguration(
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .none
            )
        )
        let writing = ModelContext(container)
        writing.insert(PlaceholderRecord(name: "Comté"))
        writing.insert(PlaceholderRecord(name: "Gouda"))
        try writing.save()

        let reading = ModelContext(container)
        let sorted = FetchDescriptor<PlaceholderRecord>(sortBy: [SortDescriptor(\.name)])
        #expect(try reading.fetch(sorted).map(\.name) == ["Comté", "Gouda"])

        let oneName = "Gouda"
        let filtered = FetchDescriptor<PlaceholderRecord>(
            predicate: #Predicate { $0.name == oneName }
        )
        #expect(try reading.fetch(filtered).count == 1)
    }
}
