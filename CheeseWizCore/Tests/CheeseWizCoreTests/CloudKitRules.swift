import SwiftData

/// CloudKit's rules for a schema it is to sync, as docs/design.md lists them under
/// Constraints. The production schema can never lose a type or a field, so a model that
/// breaks one of these has to be caught before it ships.
enum CloudKitRules {
    enum Rule: String, Sendable {
        /// An attribute is optional or has a default.
        case attributeWithoutDefault
        /// Nothing is unique.
        case unique
        /// A relationship is optional.
        case requiredRelationship
        /// A relationship has an inverse.
        case relationshipWithoutInverse
        /// CloudKit refuses the deny delete rule.
        case refusedDeleteRule
    }

    struct Violation: Hashable, Sendable, CustomStringConvertible {
        let entity: String
        let property: String
        let rule: Rule
        var description: String { "\(entity).\(property): \(rule.rawValue)" }
    }

    static func violations(in schema: Schema) -> Set<Violation> {
        var found = Set<Violation>()
        for entity in schema.entities {
            func add(_ rule: Rule, _ property: String) {
                found.insert(Violation(entity: entity.name, property: property, rule: rule))
            }
            for attribute in entity.attributes {
                if !attribute.isOptional, attribute.defaultValue == nil {
                    add(.attributeWithoutDefault, attribute.name)
                }
                if attribute.isUnique { add(.unique, attribute.name) }
            }
            for constraint in entity.uniquenessConstraints {
                add(.unique, constraint.joined(separator: "+"))
            }
            for relationship in entity.relationships {
                if !relationship.isOptional { add(.requiredRelationship, relationship.name) }
                if relationship.inverseName == nil {
                    add(.relationshipWithoutInverse, relationship.name)
                }
                if relationship.deleteRule == .deny {
                    add(.refusedDeleteRule, relationship.name)
                }
            }
        }
        return found
    }
}
