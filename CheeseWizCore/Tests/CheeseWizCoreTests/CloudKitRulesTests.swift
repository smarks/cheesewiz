import SwiftData
import Testing

@testable import CheeseWizCore

struct CloudKitRulesTests {
    @Test func everyModelOfTheBookKeepsCloudKitsRules() {
        let schema = Schema(versionedSchema: BookSchemaV1.self)
        // An empty schema would keep every rule.
        #expect(schema.entities.count == BookSchemaV1.models.count)
        #expect(CloudKitRules.violations(in: schema) == [])
    }

    @Test(arguments: BrokenCase.allCases)
    func aModelThatBreaksARuleIsCaught(broken: BrokenCase) {
        #expect(CloudKitRules.violations(in: Schema(broken.models)) == [broken.violation])
    }

    /// The same question put to Core Data. `BrokenUniqueAttribute` rides along because the
    /// check can only be run on a model it refuses; see `CoreDataCloudKitCheck`. The whole
    /// reason has to be the one that model gets alone, so that a complaint about the book
    /// in any shape, and not only a line naming an entity, would show.
    @Test(.timeLimit(.minutes(1)))
    func coreDataRefusesNothingInTheBook() async throws {
        let result = await #expect(
            processExitsWith: .success,
            observing: [\.standardOutputContent]
        ) {
            CoreDataCloudKitCheck.reportAndExit([
                ("alone", [BrokenUniqueAttribute.self]),
                ("book", BookSchemaV1.models + [BrokenUniqueAttribute.self]),
            ])
        }
        let refusals = try CoreDataCloudKitCheck.refusals(in: result)
        let alone = try #require(refusals["alone"])
        #expect(alone.entities == ["BrokenUniqueAttribute"])
        #expect(refusals["book"]?.reason == alone.reason)
    }

    /// Shows that Core Data's answer is read correctly, and that it and the rules above
    /// agree about which models are broken.
    @Test(.timeLimit(.minutes(1)))
    func coreDataRefusesEachModelThatBreaksARule() async throws {
        let result = await #expect(
            processExitsWith: .success,
            observing: [\.standardOutputContent]
        ) {
            CoreDataCloudKitCheck.reportAndExit(BrokenCase.allCases.map { ("\($0)", $0.models) })
        }
        let expected = BrokenCase.allCases.map { ("\($0)", Set([$0.violation.entity])) }
        #expect(
            try CoreDataCloudKitCheck.refusals(in: result).mapValues(\.entities)
                == Dictionary(uniqueKeysWithValues: expected)
        )
    }
}
