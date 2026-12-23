//
//  AttributedSet.swift
//  SwiftLintRuleStudio
//
//  The rule sets ``ResolvedConfigurationEngine`` merges config layers into.
//

/// A rule set with per-rule attribution to the layer that last set it.
struct AttributedSet {
    private var members: Set<String> = []
    private var attribution: [String: ConfigLayer] = [:]

    mutating func insert(_ rule: String, setBy layer: ConfigLayer) {
        members.insert(rule)
        attribution[rule] = layer
    }

    func contains(_ rule: String) -> Bool { members.contains(rule) }

    /// The layer that last set `rule`, if it is in the set.
    func layer(of rule: String) -> ConfigLayer? { attribution[rule] }

    mutating func remove(_ rule: String) {
        members.remove(rule)
        attribution[rule] = nil
    }

    func decisions() -> [ResolvedRuleDecision] {
        members.sorted().compactMap { rule in
            attribution[rule].map { ResolvedRuleDecision(identifier: rule, setBy: $0) }
        }
    }
}

extension ResolvedConfigurationEngine {
    /// The `only_rules` whitelist, from the deepest layer that declares one on.
    struct OnlyRules {
        let declaredBy: ConfigLayer
        var rules = AttributedSet()
        /// The custom rules among them.
        var customRules: Set<String> = []
    }
}
