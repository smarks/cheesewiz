import SwiftData

@testable import CheeseWizCore

// Models that each break one of CloudKit's rules, to show that the checks catch it.
//
// None of them refers to a model of the book. SwiftData keeps what it learns of a model
// class for as long as the process runs: in a trial, a broken model that pointed at a sound
// one turned up in a Core Data model made afterward from the sound ones alone.

@Model
final class BrokenUniqueAttribute {
    @Attribute(.unique) var name: String = ""
    init() {}
}

@Model
final class BrokenUniquePair {
    #Unique<BrokenUniquePair>([\.first, \.second])
    var first: String = ""
    var second: String = ""
    init() {}
}

@Model
final class BrokenAttributeWithoutDefault {
    var name: String
    init(name: String) { self.name = name }
}

@Model
final class BrokenRequiredToOne {
    var owner: BrokenRequiredToOneOwner
    init(owner: BrokenRequiredToOneOwner) { self.owner = owner }
}

@Model
final class BrokenRequiredToOneOwner {
    @Relationship(inverse: \BrokenRequiredToOne.owner) var owned: [BrokenRequiredToOne]? = []
    init() {}
}

@Model
final class BrokenRequiredToMany {
    @Relationship(inverse: \BrokenRequiredToManyPart.whole)
    var parts: [BrokenRequiredToManyPart] = []
    init() {}
}

@Model
final class BrokenRequiredToManyPart {
    var whole: BrokenRequiredToMany?
    init() {}
}

@Model
final class BrokenOneWay {
    var target: BrokenOneWayTarget?
    init() {}
}

@Model
final class BrokenOneWayTarget {
    var name: String = ""
    init() {}
}

@Model
final class BrokenDeny {
    @Relationship(deleteRule: .deny, inverse: \BrokenDenyPart.whole)
    var parts: [BrokenDenyPart]? = []
    init() {}
}

@Model
final class BrokenDenyPart {
    var whole: BrokenDeny?
    init() {}
}

/// One broken rule, the models that break it, and what the check should say of them.
enum BrokenCase: CaseIterable, Sendable {
    case uniqueAttribute
    case uniquePair
    case attributeWithoutDefault
    case requiredToOne
    case requiredToMany
    case oneWay
    case deny

    var models: [any PersistentModel.Type] {
        switch self {
        case .uniqueAttribute: [BrokenUniqueAttribute.self]
        case .uniquePair: [BrokenUniquePair.self]
        case .attributeWithoutDefault: [BrokenAttributeWithoutDefault.self]
        case .requiredToOne: [BrokenRequiredToOne.self, BrokenRequiredToOneOwner.self]
        case .requiredToMany: [BrokenRequiredToMany.self, BrokenRequiredToManyPart.self]
        case .oneWay: [BrokenOneWay.self, BrokenOneWayTarget.self]
        case .deny: [BrokenDeny.self, BrokenDenyPart.self]
        }
    }

    var violation: CloudKitRules.Violation {
        switch self {
        case .uniqueAttribute:
            .init(entity: "BrokenUniqueAttribute", property: "name", rule: .unique)
        case .uniquePair:
            .init(entity: "BrokenUniquePair", property: "first+second", rule: .unique)
        case .attributeWithoutDefault:
            .init(
                entity: "BrokenAttributeWithoutDefault",
                property: "name",
                rule: .attributeWithoutDefault
            )
        case .requiredToOne:
            .init(entity: "BrokenRequiredToOne", property: "owner", rule: .requiredRelationship)
        case .requiredToMany:
            .init(entity: "BrokenRequiredToMany", property: "parts", rule: .requiredRelationship)
        case .oneWay:
            .init(entity: "BrokenOneWay", property: "target", rule: .relationshipWithoutInverse)
        case .deny:
            .init(entity: "BrokenDeny", property: "parts", rule: .refusedDeleteRule)
        }
    }
}
