import CheeseWizCore

/// The text in the tags field of one cheese, before it is a tag. The open book holds it, so
/// that it stays while no field has the cursor, and becomes a tag however the reader goes on:
/// to another field, to another page or out of the app.
struct TypedTag {
    let kind: AttributeKind
    let cheese: Cheese
    let text: String
    /// The suggestion the arrows have reached. A new text has reached none.
    fileprivate(set) var reached: AttributeValue?
    /// The text without the line break that Return has just put into it, as it does on iOS.
    fileprivate var textAtReturn: String?

    /// Nothing but the space that follows a comma, which begins no tag.
    var isBlank: Bool { text.allSatisfy(\.isWhitespace) }

    /// As in a field that is empty or blank, or will be once the page has caught up with the
    /// comma or the Return before this one.
    var isReturnInEmptyField: Bool {
        text.last?.isNewline == true && names.dropLast().last?.allSatisfy(\.isWhitespace) == true
    }
}

extension OpenBook {
    func typeTag(_ text: String, ofKind kind: AttributeKind, on cheese: Cheese) {
        let before = typedTag?.cheese == cheese ? typedTag : nil
        // On the Mac, Return has the field hand over the text it had.
        if let before, before.text == text { return }
        typedTag = text.isEmpty ? nil : TypedTag(kind: kind, cheese: cheese, text: text)
        let edit = NameEdit(from: before?.text ?? "", to: text)
        guard edit.endsTyping, edit.name == before?.text ?? "" else { return }
        typedTag?.textAtReturn = edit.name
        typedTag?.reached = before?.reached
    }

    // Those that add tags give back the ones the cheese now has by them: none if it failed,
    // which the page says.

    /// Called when the field shows a new text. A comma or a line break ends a tag, and a
    /// paste can hold several; what follows the last one goes on being typed.
    @discardableResult
    func addTagsEnded() -> [AttributeValue] {
        guard let typed = typedTag else { return [] }
        if let text = typed.textAtReturn {
            typeTag(text, ofKind: typed.kind, on: typed.cheese)
            typedTag?.reached = typed.reached
            return addTagByReturn()
        }
        var names = typed.names
        // With the space that follows a comma. Were the field given its text without it, letters
        // typed at that moment would be lost or change places.
        let rest = String(names.popLast() ?? "")
        guard rest != typed.text else { return [] }
        typeTag(rest, ofKind: typed.kind, on: typed.cheese)
        return addTags(names, ofKind: typed.kind, to: typed.cheese)
    }

    @discardableResult
    func addTypedTag() -> [AttributeValue] {
        guard let typed = typedTag else { return [] }
        typedTag = nil
        return addTags(typed.names, ofKind: typed.kind, to: typed.cheese)
    }

    /// Adds a tag the reader chose in place of what they were typing.
    @discardableResult
    func addSuggestedTag(_ tag: AttributeValue, to cheese: Cheese) -> [AttributeValue] {
        typedTag = nil
        return change { try $0.tick(tag, on: cheese) } == nil ? [] : [tag]
    }

    /// Adds what stands in the field as the reader goes on: the suggestion the arrows have
    /// reached, or else the text.
    func addTagLeftInField() {
        if let typedTag, let reached = typedTag.reached, tagOffer?.chosenByReturn == reached {
            addSuggestedTag(reached, to: typedTag.cheese)
        } else {
            addTypedTag()
        }
    }

    /// A name that shows nothing is passed over: there is nothing in it to lose.
    private func addTags(
        _ typed: [Substring],
        ofKind kind: AttributeKind,
        to cheese: Cheese
    ) -> [AttributeValue] {
        let names = typed.map(String.init).filter { snapshot.problem(withName: $0) == nil }
        guard !names.isEmpty else { return [] }
        return change { book in
            try names.map { name in
                let tag = try book.value(ofKind: kind, named: name)
                try book.tick(tag, on: cheese)
                return tag
            }
        } ?? []
    }

    // MARK: The keys

    /// Nil while nothing is typed, or only a space.
    var tagOffer: TagOffer? {
        typedTag.flatMap { $0.isBlank ? nil : TagOffer(for: $0, in: snapshot) }
    }

    /// Goes down or up the suggestions, and up from the first back to the text, unless that
    /// is the name of the first. False when there is nowhere to go.
    func moveAmongSuggestedTags(_ step: Int) -> Bool {
        guard let offer = tagOffer else { return false }
        let text = -1
        let top = offer.whole == .suggested ? 0 : text
        let current = offer.chosenByReturn.flatMap(offer.suggestions.firstIndex(of:)) ?? text
        let next = min(max(current + step, top), offer.suggestions.count - 1)
        guard next != current else { return false }
        typedTag?.reached = next == text ? nil : offer.suggestions[next]
        return true
    }

    /// Adds what Return is aimed at. A space is taken out of the field. Another name that shows
    /// nothing stays, and the page says what is wrong with it.
    @discardableResult
    func addTagByReturn() -> [AttributeValue] {
        guard let typedTag, let offer = tagOffer else {
            self.typedTag = nil
            return []
        }
        if let tag = offer.chosenByReturn { return addSuggestedTag(tag, to: typedTag.cheese) }
        return snapshot.problem(withName: typedTag.text) == nil ? addTypedTag() : []
    }
}

extension TypedTag {
    /// The text between line breaks and commas, Japanese and Chinese ones too.
    fileprivate var names: [Substring] {
        text.split(omittingEmptySubsequences: false) {
            $0.isNewline || ",、，".contains($0)  // not displayed
        }
    }
}

/// What the page says, under the tags field, of the text in it.
struct TagOffer {
    /// Tags of the book that hold the text and are not on the cheese, the one with that
    /// very name first.
    let suggestions: [AttributeValue]
    /// How many more there are than the page has room for.
    let hiddenCount: Int
    let whole: Whole
    /// The suggestion that Return adds: the one the arrows have reached, or the one of that
    /// very name. Nil when Return is for the text.
    let chosenByReturn: AttributeValue?

    /// What the text is as the name of a tag.
    enum Whole: Equatable {
        case new(String)
        /// The first of the suggestions.
        case suggested
        /// The name of a tag the cheese has.
        case onCheese(String)
        case refused(BookError)
    }

    private static let room = 5

    init(for typed: TypedTag, in snapshot: BookSnapshot) {
        guard let name = TypedName(showing: typed.text) else {
            whole = .refused(.emptyName)
            suggestions = []
            hiddenCount = 0
            chosenByReturn = nil
            return
        }
        let tags = snapshot.values(tickedOn: typed.cheese)
        let named = snapshot.value(ofKind: typed.kind, named: typed.text)
        if let named {
            whole = tags.contains(named) ? .onCheese(named.name) : .suggested
        } else {
            whole = .new(name.text)
        }
        let holding = snapshot.values(ofKind: typed.kind, matching: typed.text)
            .filter { !tags.contains($0) }
        let ordered = holding.filter { $0 == named } + holding.filter { $0 != named }
        suggestions = Array(ordered.prefix(Self.room))
        hiddenCount = holding.count - suggestions.count
        chosenByReturn =
            suggestions.first { $0 == typed.reached } ?? suggestions.first { $0 == named }
    }
}
