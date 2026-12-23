//
//  CustomRuleConflict.swift
//  SwiftLintRuleStudio
//
//  A custom rule whose identifier collides with a built-in SwiftLint rule.
//  SwiftLint allows this silently: it reports both rules under the same
//  identifier, and one entry in disabled_rules turns off both. This advisory
//  surfaces that.
//

/// An advisory that a `custom_rules` entry shares its name with a built-in rule.
public struct CustomRuleConflict: Identifiable, Sendable {
    /// The colliding identifier (shared by the custom rule and a built-in rule).
    nonisolated public let ruleIdentifier: String

    nonisolated public var id: String { ruleIdentifier }

    nonisolated public init(ruleIdentifier: String) {
        self.ruleIdentifier = ruleIdentifier
    }

    /// A soft, user-facing advisory message.
    nonisolated public var message: String {
        "Custom rule '\(ruleIdentifier)' shares its name with a built-in SwiftLint rule. "
            + "SwiftLint reports both under that name, so their violations are hard to tell apart, "
            + "and that name in disabled_rules turns off both. Consider renaming the custom rule."
    }
}
