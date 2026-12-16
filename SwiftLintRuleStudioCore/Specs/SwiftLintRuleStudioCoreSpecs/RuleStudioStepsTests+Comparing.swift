/// The scenarios about the change summary and Compare Configs that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let rules = """
            Given SwiftLint has these rules:
              | rule        | kind     |
              | force_cast  | standard |
              | empty_count | opt-in   |

        """

    /// Turns `force_cast` back on in the file `config` starts with.
    nonisolated private static let change = """
            When the .swiftlint.yml becomes:
              \"""
              opt_in_rules: [empty_count]
              \"""

        """

    /// Server turns `force_cast` off, and Client doesn't.
    nonisolated private static let server = """
            Given the .swiftlint.yml of Server:
              \"""
              disabled_rules: [force_cast]
              \"""

        """

    nonisolated private static let client = """
            Given the .swiftlint.yml of Client:
              \"""
              reporter: json
              \"""

        """

    nonisolated private static let noChange = "the change summary shows no change in what SwiftLint checks"
    nonisolated private static let noDifferences = "Compare Configs shows no differences"

    nonisolated static let comparing: [FailingCase] = [
        FailingCase(
            testDescription: "a change summary with an entry too few",
            steps: rules + config + change + """
                    Then the change summary shows:
                      | section | rule | line |

                """,
            failingStep: "the change summary shows:",
            message: "+ | Rules turned on | force_cast |"
        ),
        FailingCase(
            testDescription: "a change summary under columns the step doesn't know",
            steps: rules + config + change + """
                    Then the change summary shows:
                      | section         | rule       |
                      | Rules turned on | force_cast |

                """,
            failingStep: "the change summary shows:",
            message: "They have to be section, rule, line."
        ),
        FailingCase(
            testDescription: "a change, said to be none",
            steps: rules + config + change + "    Then \(noChange)\n",
            failingStep: noChange,
            message: "The change summary shows Rules turned on: force_cast."
        ),
        FailingCase(
            testDescription: "a change summary of a file that hasn't changed",
            steps: rules + config + "    Then \(noChange)\n",
            failingStep: noChange,
            message: "The .swiftlint.yml hasn't changed"
        ),
        FailingCase(
            testDescription: "a change summary before the app knows any rules",
            steps: config + change + "    Then \(noChange)\n",
            failingStep: noChange,
            message: "The app knows no rules yet"
        ),
        FailingCase(
            testDescription: "a change with no file to change",
            steps: rules + change,
            failingStep: "the .swiftlint.yml becomes:",
            message: "No .swiftlint.yml yet"
        ),
        FailingCase(
            testDescription: "a list of no rules",
            steps: """
                    Given SwiftLint has these rules:
                      | rule | kind |

                """,
            failingStep: "SwiftLint has these rules:",
            message: "The table lists no rules"
        ),
        FailingCase(
            testDescription: "a comparison with the sides swapped",
            steps: rules + server + client + """
                    Then Compare Configs shows:
                      | section             | rule       | line |
                      | Runs only with Left | force_cast |      |

                """,
            failingStep: "Compare Configs shows:",
            message: "+ | Runs only with Right | force_cast |"
        ),
        FailingCase(
            testDescription: "a difference, said to be none",
            steps: rules + server + client + "    Then \(noDifferences)\n",
            failingStep: noDifferences,
            message: "Compare Configs shows Runs only with Right: force_cast; Other Settings: reporter: default → json."
        ),
        FailingCase(
            testDescription: "a comparison of one project",
            steps: rules + server + "    Then \(noDifferences)\n",
            failingStep: noDifferences,
            message: "the scenario has 1."
        ),
        FailingCase(
            testDescription: "a third project",
            steps: rules + server + client + """
                    Given the .swiftlint.yml of Tools:
                      \"""
                      reporter: json
                      \"""

                """,
            failingStep: "the .swiftlint.yml of Tools:",
            message: "the scenario has two already."
        ),
    ]
}
