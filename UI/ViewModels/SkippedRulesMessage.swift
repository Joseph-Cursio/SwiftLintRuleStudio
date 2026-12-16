//
//  SkippedRulesMessage.swift
//  SwiftLintRuleStudio
//

/// What the Rule Browser says about the rules Set Severity skips because they are off.
enum SkippedRulesMessage {
    /// How many rules are named before the rest are only counted.
    private static let namedLimit = 5

    /// For the preview, when the other selected rules get the severity.
    static func someSkipped(_ ruleIds: [String]) -> String {
        ruleIds.count == 1
            ? "1 rule is off, so its severity won't be set: \(names(ruleIds))"
            : "\(ruleIds.count) rules are off, so their severity won't be set: \(names(ruleIds))"
    }

    /// For the alert shown instead of a preview, when no selected rule gets it.
    static func allSkipped(_ ruleIds: [String]) -> String {
        let reason = "SwiftLint warns about settings for a rule that is off."
        return ruleIds.count == 1
            ? "\(names(ruleIds)) is off, so its severity can't be set. \(reason) Enable it first."
            : "The selected rules are off, so their severity can't be set. \(reason) Enable them first."
    }

    private static func names(_ ruleIds: [String]) -> String {
        let named = ruleIds.prefix(namedLimit).joined(separator: ", ")
        let rest = ruleIds.count - namedLimit
        return rest > 0 ? "\(named) and \(rest) more" : named
    }
}
