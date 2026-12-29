import Foundation
import SwiftData

/// Every `Removal` in the book, read once, as the decision that stands for each target:
/// the latest one. A removal that arrives late from another device, dated before a
/// restore, is not the latest and so changes nothing.
struct RemovalLedger {
    /// What the latest decision about a target makes of it.
    enum Disposition {
        /// Never removed, or restored.
        case inBook
        case removed
        /// The latest decision is an action this version of the app does not know.
        case setAside
    }

    private struct Decision {
        let date: Date
        let action: RemovalAction

        /// Whether this decision replaces the other: the later one does. Of two made at
        /// one moment the order is fixed, so that every device reads them alike however
        /// they arrive: an action not known here over a removal, a removal over a
        /// restore, and of two not known here the later word in the alphabet.
        func overrides(_ other: Decision) -> Bool {
            (date, rank, action.storedKey) > (other.date, other.rank, other.action.storedKey)
        }

        private var rank: Int {
            switch action {
            case .restore: 0
            case .remove: 1
            case .unknown: 2
            }
        }
    }

    private var latest: [String: Decision] = [:]

    init(_ removals: [Removal]) {
        for removal in removals where removal.hasArrived {
            let decision = Decision(date: removal.createdDate, action: removal.action)
            if let known = latest[removal.target], !decision.overrides(known) { continue }
            latest[removal.target] = decision
        }
    }

    init(in context: ModelContext) throws {
        self.init(try context.fetch(FetchDescriptor<Removal>()))
    }

    func disposition(of target: RemovalTarget) -> Disposition {
        switch latest[target.storedForm]?.action {
        case nil, .restore: .inBook
        case .remove: .removed
        case .unknown: .setAside
        }
    }

    /// What the latest decision makes of a record that cannot fold, such as a recipe or a
    /// photo. Nil for one that is not there to show. This is the one place that reads
    /// either.
    func disposition(of record: some Removable) -> Disposition? {
        record.isPresent ? disposition(of: record.removalTarget) : nil
    }

    /// Whether a gallery shows the photo: it is there to show, and no removal hides it.
    func shows(_ photo: Photo) -> Bool {
        disposition(of: photo) == .inBook
    }

    /// The date for a new decision about this target, made now. It is the present, moved
    /// to a second after the decision it answers when that one is less than a second
    /// old or is dated later than now, as it is when another device's clock runs ahead.
    /// What the reader does on this device then takes effect on this device, and on any
    /// other that has seen as much.
    func dateForDecision(about target: RemovalTarget, now: Date) -> Date {
        guard let known = latest[target.storedForm] else { return now }
        let answered = known.date.timeIntervalSinceReferenceDate
        // So far off that a second is less than the gap between two dates, the next date
        // there is has to do.
        let justAfter = max(answered + Self.step, answered.nextUp)
        return max(now, Date(timeIntervalSinceReferenceDate: justAfter))
    }

    /// A whole second, so that the order survives a store that keeps dates more coarsely
    /// than they are made. How CloudKit rounds a date is for the probe to find.
    private static let step: TimeInterval = 1
}
