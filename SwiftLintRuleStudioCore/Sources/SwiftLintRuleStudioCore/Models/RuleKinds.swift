//
//  RuleKinds.swift
//  SwiftLintRuleStudio
//
//  Which rules SwiftLint has, and which of them a list has to turn on.
//

/// The rules the installed SwiftLint has, by kind. A `.swiftlint.yml` doesn't say it, and what some of its lines do
/// depends on it: `all` in `opt_in_rules` names every opt-in rule, and settings alone don't turn one on.
nonisolated public struct RuleKinds: Equatable, Sendable {
    /// For when the rules aren't loaded.
    public static let unknown = Self([])

    /// Every rule, under the name the installed SwiftLint gives it.
    public let identifiers: Set<String>
    /// The rules `all` stands for in `opt_in_rules`, under their current names. An analyzer rule isn't one.
    private let optIn: Set<String>
    /// The rules `all` stands for in `analyzer_rules`, under their current names.
    private let analyzer: Set<String>

    public init(_ rules: [Rule]) {
        func names(of kind: RuleListKind) -> Set<String> {
            Set(rules.filter { RuleListKind($0) == kind }.map { SwiftLintDeprecations.currentName(of: $0.id) })
        }
        identifiers = Set(rules.map(\.id))
        optIn = names(of: .optIn)
        analyzer = names(of: .analyzer)
    }

    /// Whether there are no rules to go by.
    public var isUnknown: Bool { identifiers.isEmpty }

    /// Whether the rule, given by its current name, is off until a list turns it on.
    func needsList(_ ruleId: String) -> Bool {
        optIn.contains(ruleId) || analyzer.contains(ruleId)
    }

    /// The rules a config's `opt_in_rules` turn on in default mode (`RulesMode.init`), under their current names.
    func optInRules(_ written: [String]?) -> [String] {
        Self.named(in: written) + (Self.namesAll(written) ? optIn.sorted() : [])
    }

    /// The same for `analyzer_rules`, where `all` takes the place of the other entries.
    func analyzerRules(_ written: [String]?) -> [String] {
        Self.namesAll(written) ? analyzer.sorted() : Self.named(in: written)
    }

    /// Whether the list has `all` among its entries.
    static func namesAll(_ written: [String]?) -> Bool {
        written?.contains(RuleLists.all) ?? false
    }

    /// The rules a list names one by one, each under its current name. `all` is no rule: in `disabled_rules` and
    /// `only_rules`, and in `analyzer_rules` beside `only_rules`, SwiftLint warns about it and ignores it.
    static func named(in written: [String]?) -> [String] {
        (written ?? []).filter { $0 != RuleLists.all }.map(SwiftLintDeprecations.currentName(of:))
    }
}
