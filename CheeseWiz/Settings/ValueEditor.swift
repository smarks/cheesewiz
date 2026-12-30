import CheeseWizCore
import Foundation
import Observation

/// One value of a list while the reader renames it, merges it into another or deletes it.
@MainActor
@Observable
final class ValueEditor {
    let book: OpenBook
    let kind: AttributeKind
    /// After a merge, the one that was kept.
    private(set) var value: AttributeValue
    private(set) var isDeleted = false
    var typedName: String
    /// What the reader is being asked.
    var question: Question?

    init(book: OpenBook, kind: AttributeKind, value: AttributeValue) {
        self.book = book
        self.kind = kind
        self.value = value
        typedName = value.name
    }

    var pageCount: Int { book.snapshot.pageCount(showingAnyOf: [value]) }

    /// The other values of the list whose names hold this text; all of them for no text.
    func others(matching typed: String = "") -> [AttributeValue] {
        book.snapshot.values(ofKind: kind, matching: typed).filter { $0 != value }
    }

    // MARK: Renaming

    /// What stands in the way of the name typed so far.
    var nameProblem: LocalizedStringResource? {
        if let problem = book.snapshot.problem(withName: typedName) { return problem.reason }
        let owner = book.snapshot.value(ofKind: kind, named: typedName)
        return owner.flatMap { $0 == value ? nil : .settingsValueTaken($0.name) }
    }

    /// Gives the value the name typed. A name that shows nothing is dropped, and one that
    /// belongs to another value raises the question whether to merge the two. False when the
    /// name is still in the field, waiting for an answer or refused by the book.
    @discardableResult
    func commitName() -> Bool {
        guard !isDeleted, typedName != value.name else { return true }
        guard book.snapshot.problem(withName: typedName) == nil else {
            dropName()
            return true
        }
        switch book.change({ try $0.rename(value, to: typedName) }) {
        case .renamed:
            dropName()
            return true
        case .refused(let owner):
            question = questionOfMerging(into: owner)
            return false
        case nil:
            // A row above the page says why.
            return false
        }
    }

    /// Gives the value the name typed so far, for a reader who leaves the app in the middle
    /// of it. A name that it cannot have stays in the field, where they find it again.
    func saveTypedName() {
        guard !isDeleted, typedName != value.name, nameProblem == nil else { return }
        book.change { try $0.rename(value, to: typedName) }
    }

    /// Puts the name the value has in the field.
    private func dropName() {
        typedName = value.name
    }

    // MARK: Merging and deleting

    func questionOfMerging(into kept: AttributeValue) -> Question {
        let count = book.snapshot.pageCount(showingAnyOf: [value, kept])
        let pages = String(localized: .contentsCount(count))
        return Question(
            title: .settingsMergeTitle(value.name, kept.name),
            message: count == 0
                ? .settingsMergeUnused(value.name)
                : .settingsMergePages(pages, kept.name, value.name),
            confirm: .settingsMergeConfirm,
            isDestructive: false,
            yes: { [self] in merge(into: kept) },
            no: { [self] in dropName() }
        )
    }

    private func merge(into kept: AttributeValue) {
        guard book.change({ try $0.merge(value, into: kept) }) != nil else { return }
        value = kept
        dropName()
    }

    func askToDelete() {
        guard commitName() else { return }
        let count = pageCount
        question = Question(
            title: .settingsDeleteTitle(value.name),
            message: count == 0 ? .settingsDeleteUnused : .settingsDeleteUsed(count),
            confirm: .settingsDeleteConfirm,
            yes: { [self] in isDeleted = book.change { try $0.delete(value) } != nil }
        )
    }
}
