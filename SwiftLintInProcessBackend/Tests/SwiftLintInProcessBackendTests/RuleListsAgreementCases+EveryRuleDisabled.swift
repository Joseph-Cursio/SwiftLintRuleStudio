extension RuleListsAgreementCases {
    /// Configs whose `disabled_rules` names every rule `only_rules` lists.
    static let everyRuleDisabledCases: [Case] = [
        Case(
            name: "Every only_rules entry disabled: the repair keeps only_rules rather than empty it",
            yaml: """
                only_rules:
                  - todo
                disabled_rules:
                  - todo

                """,
            rejected: true,
            expected: .exactly(["todo"])
        ),
        Case(
            name: "Every only_rules entry disabled: a disabled analyzer rule still leaves analyzer_rules",
            yaml: """
                only_rules:
                  - todo
                disabled_rules:
                  - todo
                  - unused_import
                analyzer_rules:
                  - unused_import
                  - explicit_self

                """,
            rejected: true,
            expected: .exactly(["todo", "explicit_self"])
        ),
    ]
}
