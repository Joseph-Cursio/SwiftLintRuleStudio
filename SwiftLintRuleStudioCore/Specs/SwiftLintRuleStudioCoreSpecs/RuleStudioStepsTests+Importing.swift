/// The scenarios about Import Config that a step must fail.
extension RuleStudioStepsTests {
    /// An import with one rule in it.
    nonisolated private static let validImport = """
            Given a config to import:
              \"""
              disabled_rules: [todo]
              \"""

        """

    nonisolated private static let emptyImport = """
            Given a config to import:
              \"""
              reporter: json
              \"""

        """

    nonisolated private static let rules = """
            Given SwiftLint has these rules:
              | rule | kind     |
              | todo | standard |

        """

    nonisolated private static let noFile = "the project has no .swiftlint.yml"
    nonisolated private static let warns = "the import preview warns:"
    nonisolated private static let valid = "the import preview calls it valid"
    nonisolated private static let counts = "the import preview counts these changes for Merge:"
    nonisolated private static let hasNoCount = "the import preview has no count for Merge"

    nonisolated static let importing: [FailingCase] = applyingImports + previewingImports

    nonisolated private static let applyingImports: [FailingCase] = [
        FailingCase(
            testDescription: "a project with a file, said to have none",
            steps: config + "    And \(noFile)\n",
            failingStep: noFile,
            message: "The scenario has given the project a .swiftlint.yml already."
        ),
        FailingCase(
            testDescription: "an import with no config to import",
            steps: config + "    When the user imports it with Merge\n",
            failingStep: "the user imports it with Merge",
            message: "Nothing to import yet"
        ),
        FailingCase(
            testDescription: "a way to import that doesn't exist",
            steps: config + validImport + "    When the user imports it with Append\n",
            failingStep: "the user imports it with Append",
            message: "\"Append\" is no way to import. It is Merge or Replace."
        ),
        FailingCase(
            testDescription: "an import that changes the file, said to leave it",
            steps: config + validImport + """
                    When the user imports it with Replace
                    Then the .swiftlint.yml is now:
                      \"""
                      disabled_rules: [force_cast]
                      opt_in_rules: [empty_count]
                      \"""

                """,
            failingStep: "the .swiftlint.yml is now:",
            message: "+ | disabled_rules: [todo]       |"
        ),
        FailingCase(
            testDescription: "a refused import, passed over",
            steps: config + """
                    And a config to import:
                      \"""
                      only_rules: [todo]
                      disabled_rules: [force_cast]
                      \"""
                    When the user imports it with Merge
                    Then the app finds nothing to repair

                """,
            failingStep: "the app finds nothing to repair",
            message: "The app refused the change"
        ),
    ]

    nonisolated private static let previewingImports: [FailingCase] = [
        FailingCase(
            testDescription: "a valid import, said to have a warning",
            steps: validImport + """
                    Then \(warns)
                      | warning                                         |
                      | Configuration appears empty - no rules defined. |

                """,
            failingStep: warns,
            message: "the feature has 1 row, and the result has 0 rows"
        ),
        FailingCase(
            testDescription: "an import with a warning, called valid",
            steps: emptyImport + "    Then \(valid)\n",
            failingStep: valid,
            message: "The import preview shows Configuration appears empty"
        ),
        FailingCase(
            testDescription: "a count with a change too few",
            steps: rules + config + validImport + """
                    Then \(counts)
                      | change |

                """,
            failingStep: counts,
            message: "+ | 1 rule(s) turned off |"
        ),
        FailingCase(
            testDescription: "a count with no file to compare",
            steps: rules + validImport + """
                    Then \(counts)
                      | change |

                """,
            failingStep: counts,
            message: "The import preview has no count for Merge."
        ),
        FailingCase(
            testDescription: "an import with a count, said to have none",
            steps: config + validImport + "    Then \(hasNoCount)\n",
            failingStep: hasNoCount,
            message: "The import preview has a count for Merge."
        ),
    ]
}
