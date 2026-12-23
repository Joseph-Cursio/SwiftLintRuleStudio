//
//  CustomRuleConflictDetector.swift
//  SwiftLintRuleStudio
//
//  Detects `custom_rules` entries whose identifier collides with a built-in
//  SwiftLint rule. SwiftLint emits no warning for this, so the app surfaces it.
//

/// Finds custom rules that shadow a built-in rule of the same name.
public struct CustomRuleConflictDetector {
    /// Creates a detector.
    nonisolated public init() {
        // Declared only to make the initializer public.
    }

    /// The custom rules whose identifier also names a built-in rule.
    ///
    /// - Parameters:
    ///   - customRuleIdentifiers: names defined under the config's `custom_rules`.
    ///   - builtInRuleIdentifiers: the SwiftLint built-in rule catalog (e.g. from
    ///     ``RuleRegistry``).
    nonisolated public func conflicts(
        customRuleIdentifiers: Set<String>,
        builtInRuleIdentifiers: Set<String>
    ) -> [CustomRuleConflict] {
        customRuleIdentifiers
            .intersection(builtInRuleIdentifiers)
            .sorted()
            .map(CustomRuleConflict.init(ruleIdentifier:))
    }

    /// The custom rules SwiftLint can use, of `config` and of the configs it knows to be linked to it (see
    /// ``ConfigTreeDiscovery/loadConfigKnowingLinkedRules(at:)``). One with settings SwiftLint can't use never
    /// runs, so its name does no harm.
    public func customRuleIdentifiers(in config: YAMLConfig) -> Set<String> {
        config.ruleListSequence.usableCustomRules
    }

    /// Convenience: conflicts for a parsed config against a built-in catalog.
    public func conflicts(
        in config: YAMLConfig,
        builtInRuleIdentifiers: Set<String>
    ) -> [CustomRuleConflict] {
        conflicts(
            customRuleIdentifiers: customRuleIdentifiers(in: config),
            builtInRuleIdentifiers: builtInRuleIdentifiers
        )
    }

    /// The conflicts to show with one of `tree`'s configs: those of the rules it defines, and for the root's, of
    /// those that the configs it pulls in define.
    public func conflicts(
        in discovered: DiscoveredConfig,
        of tree: ConfigTree,
        builtInRuleIdentifiers: Set<String>
    ) -> [CustomRuleConflict] {
        guard var config = discovered.config else { return [] }
        if discovered.isRoot, tree.appliesRootConfiguration {
            config.linkedRules = LinkedRuleLists(tree.rootGraph.filter { !$0.isRoot })
        }
        return conflicts(in: config, builtInRuleIdentifiers: builtInRuleIdentifiers)
    }
}
