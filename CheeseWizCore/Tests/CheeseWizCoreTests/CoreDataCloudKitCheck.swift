import CoreData
import Foundation
import SwiftData
import Testing

/// Core Data's own check of a model for CloudKit, which is what refuses a model on a
/// device. It runs when a store is opened with CloudKit options, before iCloud is reached.
///
/// It is only ever run in a process of its own, as an exit test, and only on models it
/// will refuse, because the rest of what Core Data does there cannot be survived by a test
/// process, which has no bundle identifier and no iCloud entitlement:
/// - a model that passes starts to sync, and that has ended the process within seconds;
/// - the sync delegate of any attempt, refused or not, raises an exception when it is
///   deallocated, which in a test is whenever its autorelease pool next drains.
/// So every model handed over includes one that fails, nothing made here is released, and
/// the process leaves as soon as it has printed what it was told.
enum CoreDataCloudKitCheck {
    /// Core Data's whole reason for refusing one list of models.
    struct Refusal: Codable, Equatable {
        let label: String
        let reason: String

        /// The reason lists each broken rule and, under it, a line for each property that
        /// breaks it, such as "Cheese: name".
        var entities: Set<String> {
            Set(
                reason.split(whereSeparator: \.isNewline)
                    .compactMap { $0.firstMatch(of: /^(\w+):/)?.output.1 }.map(String.init)
            )
        }
    }

    private static let mark = "core-data-refuses "

    /// Opens a store for each list of models, prints why Core Data refuses each, and ends
    /// the process. Never returns, so nothing it made is deallocated.
    static func reportAndExit(
        _ attempts: [(label: String, models: [any PersistentModel.Type])]
    ) -> Never {
        ExitTestChild.endIfStillRunningAfterHalfAMinute()
        var kept: [AnyObject] = []
        for attempt in attempts {
            guard let model = NSManagedObjectModel.makeManagedObjectModel(for: attempt.models)
            else { ExitTestChild.fail("no Core Data model could be made for \(attempt.label)") }
            let container = NSPersistentCloudKitContainer(
                name: attempt.label,
                managedObjectModel: model
            )
            // An address SQLite keeps in memory, so the attempt leaves no file behind.
            let store = NSPersistentStoreDescription(url: URL(filePath: "/dev/null"))
            store.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
                containerIdentifier: "iCloud.example.cloudkit-rules"
            )
            container.persistentStoreDescriptions = [store]
            kept += [container, store]
            var loaded = false
            var refusal: (any Error)?
            container.loadPersistentStores { _, error in
                loaded = true
                refusal = error
            }
            guard loaded else { ExitTestChild.fail("\(attempt.label): the store gave no answer") }
            // Accepted, which was not meant to happen: leave before the sync starts.
            guard let refusal else { ExitTestChild.fail("\(attempt.label): the model was accepted") }
            // An error that does not say why is some other failure, not this check's answer.
            guard let reason = (refusal as NSError).localizedFailureReason else {
                ExitTestChild.fail("\(attempt.label): refused without a reason: \(refusal)")
            }
            guard
                let line = try? JSONEncoder().encode(Refusal(label: attempt.label, reason: reason))
            else { ExitTestChild.fail("\(attempt.label): the reason could not be written") }
            print(mark + String(decoding: line, as: UTF8.self))
        }
        withExtendedLifetime(kept) { exit(EXIT_SUCCESS) }
    }

    /// What the process above printed: its refusals, by label.
    static func refusals(in result: ExitTest.Result?) throws -> [String: Refusal] {
        let refusals = try ExitTestChild.output(of: result).split(whereSeparator: \.isNewline)
            .filter { $0.hasPrefix(mark) }
            .map { try JSONDecoder().decode(Refusal.self, from: Data($0.dropFirst(mark.count).utf8)) }
        return Dictionary(refusals.map { ($0.label, $0) }) { first, _ in first }
    }
}
