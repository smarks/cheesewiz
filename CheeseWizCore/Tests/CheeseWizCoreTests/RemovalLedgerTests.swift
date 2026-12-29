import Foundation
import Testing

@testable import CheeseWizCore

/// The ledger is built here from arrays in every order, because the order a store hands
/// records over is not fixed, and no answer may depend on it.
struct RemovalLedgerTests {
    private let target = RemovalTarget.record(UUID())

    private func removal(_ action: RemovalAction, at seconds: TimeInterval) -> Removal {
        Removal(target: target, action: action, createdDate: moment(seconds))
    }

    /// What every order of these removals makes of the target.
    private func dispositions(_ removals: [Removal]) -> Set<RemovalLedger.Disposition> {
        Set(permutations(of: removals).map { RemovalLedger($0).disposition(of: target) })
    }

    @Test func aTargetNoRemovalNamesIsInTheBook() {
        #expect(RemovalLedger([]).disposition(of: target) == .inBook)
        let other = Removal(target: .record(UUID()), action: .remove)
        #expect(RemovalLedger([other]).disposition(of: target) == .inBook)
    }

    @Test func theLatestDecisionCountsWhateverOrderTheyAreReadIn() {
        #expect(dispositions([removal(.remove, at: 100)]) == [.removed])
        #expect(dispositions([removal(.remove, at: 100), removal(.restore, at: 200)]) == [.inBook])
        #expect(dispositions([removal(.restore, at: 100), removal(.remove, at: 200)]) == [.removed])
        #expect(
            dispositions([
                removal(.remove, at: 100), removal(.restore, at: 200), removal(.remove, at: 300),
                removal(.restore, at: 400),
            ]) == [.inBook]
        )
    }

    /// Another device's removal, made before the restore, arrives after it.
    @Test func aRemovalDatedBeforeARestoreChangesNothing() {
        #expect(
            dispositions([
                removal(.remove, at: 100), removal(.restore, at: 300), removal(.remove, at: 200),
            ]) == [.inBook]
        )
    }

    @Test func ofARemovalAndARestoreAtOneMomentTheRemovalCounts() {
        #expect(dispositions([removal(.remove, at: 100), removal(.restore, at: 100)]) == [.removed])
    }

    @Test func anActionNotKnownHereSetsItsTargetAsideWhileItIsTheLatest() {
        let archive = RemovalAction.unknown("archive")
        #expect(dispositions([removal(.remove, at: 100), removal(archive, at: 200)]) == [.setAside])
        #expect(dispositions([removal(archive, at: 100), removal(.remove, at: 200)]) == [.removed])
        #expect(dispositions([removal(archive, at: 100), removal(.restore, at: 200)]) == [.inBook])
    }

    @Test func atOneMomentAnActionNotKnownHereCountsOverARemovalAndARestore() {
        let archive = RemovalAction.unknown("archive")
        #expect(dispositions([removal(archive, at: 100), removal(.remove, at: 100)]) == [.setAside])
        #expect(dispositions([removal(archive, at: 100), removal(.restore, at: 100)]) == [.setAside])
        #expect(
            dispositions([
                removal(archive, at: 100), removal(.restore, at: 100), removal(.remove, at: 100),
            ]) == [.setAside]
        )
    }

    @Test func aRemovalThatHasNotArrivedIsNotRead() {
        let halfArrived = [
            Removal(target: target, action: .remove, recordIdentifier: UnsetValue.identifier),
            Removal(target: target, action: .remove, createdDate: UnsetValue.date),
        ]
        #expect(dispositions(halfArrived) == [.inBook])
    }

    // MARK: The date of a new decision

    @Test func aDecisionAboutATargetWithNoneIsDatedNow() {
        #expect(RemovalLedger([]).dateForDecision(about: target, now: moment(500)) == moment(500))
    }

    @Test func aDecisionAnsweringAnEarlierOneIsDatedNow() {
        let ledger = RemovalLedger([removal(.remove, at: 100)])
        #expect(ledger.dateForDecision(about: target, now: moment(500)) == moment(500))
    }

    /// A clock that runs ahead on another device, or two actions within one second here.
    @Test func aDecisionAnsweringOneDatedNowOrLaterIsDatedASecondAfterIt() {
        for known in [500, 499.5, 86_900] as [TimeInterval] {
            let ledger = RemovalLedger([removal(.remove, at: known)])
            #expect(ledger.dateForDecision(about: target, now: moment(500)) == moment(known + 1))
        }
    }

    /// Whatever date another device's record carries, a decision made here comes after it.
    @Test(arguments: [.distantFuture, Date(timeIntervalSinceReferenceDate: 1e13),
        Date(timeIntervalSinceReferenceDate: 1e16), Date(timeIntervalSinceReferenceDate: 1e300),
    ] as [Date])
    func aDecisionMadeHereOutranksOneDatedHoweverFarAhead(known: Date) {
        for action in [RemovalAction.remove, .unknown("archive")] {
            let answered = Removal(target: target, action: action, createdDate: known)
            let ledger = RemovalLedger([answered])
            let date = ledger.dateForDecision(about: target, now: moment(500))
            #expect(date > known)
            let restore = Removal(target: target, action: .restore, createdDate: date)
            #expect(dispositions([answered, restore]) == [.inBook])
        }
    }
}
