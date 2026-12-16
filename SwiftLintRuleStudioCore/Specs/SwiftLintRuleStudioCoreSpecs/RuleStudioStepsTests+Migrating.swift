/// The scenarios about the Migration Assistant and Version Check that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let installed = "    Given SwiftLint 0.65.0 is installed\n"

    /// A rule SwiftLint renamed in 0.17.0, and one it removed in 0.58.0.
    nonisolated private static let oldRules = """
            Given the .swiftlint.yml:
              \"""
              disabled_rules: [variable_name]
              opt_in_rules: [inert_defer]
              \"""

        """

    nonisolated private static let plan = "the Migration Assistant, from SwiftLint 0.64.1, plans:"
    nonisolated private static let noPlan = "the Migration Assistant, from SwiftLint 0.64.1, plans nothing"
    nonisolated private static let noIssues = "Version Check finds no issues"
    nonisolated private static let newRules = "Version Check offers these rules as new or not:"

    nonisolated static let migrating: [FailingCase] = planning + checkingVersions

    nonisolated private static let planning: [FailingCase] = [
        FailingCase(
            testDescription: "a plan with a step too few",
            steps: installed + oldRules + """
                    Then \(plan)
                      | tag | step |

                """,
            failingStep: plan,
            message: "+ | Auto | Rename 'variable_name' to 'identifier_name' |"
        ),
        FailingCase(
            testDescription: "a plan under columns the step doesn't know",
            steps: installed + oldRules + """
                    Then \(plan)
                      | step                                        |
                      | Rename 'variable_name' to 'identifier_name' |

                """,
            failingStep: plan,
            message: "They have to be tag, step."
        ),
        FailingCase(
            testDescription: "a plan, said to be empty",
            steps: installed + oldRules + "    Then \(noPlan)\n",
            failingStep: noPlan,
            message: "The migration plan shows Auto: Rename 'variable_name' to 'identifier_name'."
        ),
        FailingCase(
            testDescription: "a plan before the app knows its SwiftLint",
            steps: oldRules + "    Then \(noPlan)\n",
            failingStep: noPlan,
            message: "No SwiftLint yet"
        ),
        FailingCase(
            testDescription: "a SwiftLint with no version",
            steps: "    Given SwiftLint itself is installed\n",
            failingStep: "SwiftLint itself is installed",
            message: "The step has to name a version of SwiftLint"
        ),
        FailingCase(
            testDescription: "a migration with nothing to apply",
            steps: installed + config + "    When the user applies the migration from SwiftLint 0.64.1\n",
            failingStep: "the user applies the migration from SwiftLint 0.64.1",
            message: "The plan has no Auto step"
        ),
    ]

    nonisolated private static let checkingVersions: [FailingCase] = [
        FailingCase(
            testDescription: "a report with an issue missing",
            steps: installed + oldRules + """
                    Then Version Check reports:
                      | section          | rule          | label                |
                      | Deprecated Rules | variable_name | Use: identifier_name |
                      | Renamed Rules    | variable_name | → identifier_name    |

                """,
            failingStep: "Version Check reports:",
            message: "+ | Removed Rules    | inert_defer   | Removed in 0.58.0    |"
        ),
        FailingCase(
            testDescription: "issues, said to be none",
            steps: installed + oldRules + "    Then \(noIssues)\n",
            failingStep: noIssues,
            message: "Version Check shows Removed Rules: inert_defer: Removed in 0.58.0;"
        ),
        FailingCase(
            testDescription: "a rule that isn't new, said to be",
            steps: installed + oldRules + """
                    Then \(newRules)
                      | rule            | offered |
                      | redundant_self  | yes     |
                      | identifier_name | yes     |

                """,
            failingStep: newRules,
            message: "+ | identifier_name | no      |"
        ),
        FailingCase(
            testDescription: "a list of no new rules",
            steps: installed + oldRules + """
                    Then \(newRules)
                      | rule | offered |

                """,
            failingStep: newRules,
            message: "The table lists no rules"
        ),
        FailingCase(
            testDescription: "a Fix button for a rule that isn't renamed",
            steps: installed + oldRules + "    When the user fixes the renamed rule inert_defer in Version Check\n",
            failingStep: "the user fixes the renamed rule inert_defer in Version Check",
            message: "Version Check doesn't list inert_defer as renamed"
        ),
    ]
}
