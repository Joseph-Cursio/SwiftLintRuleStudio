extension RuleListsAgreementCases {
    /// SwiftLint reads the two lists as one, and `all` in either as every rule of its kind.
    static let turnedOnCases: [Case] = [
        Case(
            name: "all under opt_in_rules is every opt-in rule but those disabled, and no analyzer rule",
            yaml: """
                opt_in_rules:
                  - all
                disabled_rules:
                  - empty_count

                """,
            rejected: false,
            expected: .defaultMode(enabled: ["explicit_init"], disabled: ["empty_count", "unused_import"])
        ),
        Case(
            name: "all under analyzer_rules is every analyzer rule, and drops the other entries",
            yaml: """
                analyzer_rules:
                  - all
                  - empty_count

                """,
            rejected: false,
            expected: .defaultMode(enabled: ["unused_import", "explicit_self"], disabled: ["empty_count"])
        ),
        Case(
            name: "An analyzer rule under opt_in_rules and an opt-in rule under analyzer_rules both run",
            yaml: """
                opt_in_rules:
                  - unused_import
                analyzer_rules:
                  - empty_count

                """,
            rejected: false,
            expected: .defaultMode(enabled: ["unused_import", "empty_count"], disabled: ["explicit_self"])
        ),
    ]
}
