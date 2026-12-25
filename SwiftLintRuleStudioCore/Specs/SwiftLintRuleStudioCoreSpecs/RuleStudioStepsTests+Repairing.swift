/// The scenarios about the app's warnings and its repair that a step must fail.
extension RuleStudioStepsTests {
    /// Lists a rule under opt_in_rules beside only_rules.
    nonisolated static let clash = """
            Given the .swiftlint.yml:
              \"""
              only_rules: [force_cast]
              opt_in_rules: [empty_count]
              \"""

        """

    /// Lists `unused_import` under both only_rules and analyzer_rules.
    nonisolated private static let listedTwice = """
            Given the .swiftlint.yml:
              \"""
              only_rules: [force_cast, unused_import]
              analyzer_rules: [unused_import]
              \"""

        """

    /// Pulls in itself.
    nonisolated private static let circle = """
            Given the .swiftlint.yml:
              \"""
              parent_config: .swiftlint.yml
              \"""

        """

    nonisolated static let repairing: [FailingCase] = [
        FailingCase(
            testDescription: "a file SwiftLint reads, said to be ignored",
            steps: config + """
                    Then the app warns that SwiftLint ignores the file

                """,
            failingStep: "the app warns that SwiftLint ignores the file",
            message: "The app finds nothing to repair."
        ),
        FailingCase(
            testDescription: "a file SwiftLint reads, said to be ignored for a reason",
            steps: config + """
                    Then the app warns that SwiftLint ignores the file, since "it is odd"

                """,
            failingStep: "the app warns that SwiftLint ignores the file, since \"it is odd\"",
            message: "The app gives no such reason for SwiftLint to ignore the file."
        ),
        FailingCase(
            testDescription: "a file SwiftLint ignores, said to be ignored on some runs",
            steps: circle + """
                    Then the app warns that SwiftLint ignores the file on some runs, since "it is odd"

                """,
            failingStep: "the app warns that SwiftLint ignores the file on some runs, since \"it is odd\"",
            message: "The app warns that SwiftLint ignores the file, since \".swiftlint.yml pulls in itself with"
        ),
        FailingCase(
            testDescription: "a file SwiftLint ignores for the way it names itself, said not to be ignored",
            steps: circle + """
                    Then the app doesn't warn that SwiftLint ignores the file

                """,
            failingStep: "the app doesn't warn that SwiftLint ignores the file",
            message: "The app warns that SwiftLint ignores the file, since \".swiftlint.yml pulls in itself with"
        ),
        FailingCase(
            testDescription: "a file SwiftLint ignores, said to count but for what it pulls in",
            steps: circle + """
                    Then the app warns that SwiftLint ignores only what the file pulls in, since "it is odd"

                """,
            failingStep: "the app warns that SwiftLint ignores only what the file pulls in, since \"it is odd\"",
            message: "The app warns that SwiftLint ignores the file, since \".swiftlint.yml pulls in itself with"
        ),
        FailingCase(
            testDescription: "a project moved to a temporary folder after its file is written",
            steps: circle + """
                    Given the project is in a temporary folder

                """,
            failingStep: "the project is in a temporary folder",
            message: "The project has files already: this step comes before those that write them."
        ),
        FailingCase(
            testDescription: "a file with clashing lists, said not to be ignored",
            steps: clash + """
                    Then the app doesn't warn that SwiftLint ignores the file

                """,
            failingStep: "the app doesn't warn that SwiftLint ignores the file",
            message: "The app warns that SwiftLint ignores the file."
        ),
        FailingCase(
            testDescription: "a file SwiftLint ignores, said to need no repair",
            steps: clash + """
                    Then the app finds nothing to repair

                """,
            failingStep: "the app finds nothing to repair",
            message: "The app warns that SwiftLint ignores the file."
        ),
        FailingCase(
            testDescription: "a file SwiftLint ignores, said to list a rule twice",
            steps: clash + """
                    Then the app warns that these rules are listed twice:
                      | rule       |
                      | force_cast |

                """,
            failingStep: "the app warns that these rules are listed twice:",
            message: "The app warns that SwiftLint ignores the file."
        ),
        FailingCase(
            testDescription: "the wrong rule, said to be listed twice",
            steps: listedTwice + """
                    Then the app warns that these rules are listed twice:
                      | rule       |
                      | force_cast |

                """,
            failingStep: "the app warns that these rules are listed twice:",
            message: "+ | unused_import |"
        ),
        FailingCase(
            testDescription: "rules listed twice, under a column the step doesn't know",
            steps: listedTwice + """
                    Then the app warns that these rules are listed twice:
                      | name          |
                      | unused_import |

                """,
            failingStep: "the app warns that these rules are listed twice:",
            message: "The table has to have one column, rule."
        ),
        FailingCase(
            testDescription: "a repair of a file that needs none",
            steps: config + """
                    When the app repairs the file

                """,
            failingStep: "the app repairs the file",
            message: "The app finds nothing to repair"
        ),
        FailingCase(
            testDescription: "a repaired file that differs by one line",
            steps: clash + """
                    When the app repairs the file
                    Then the .swiftlint.yml is now:
                      \"""
                      only_rules:
                        - force_cast
                        - explicit_init
                      \"""

                """,
            failingStep: "the .swiftlint.yml is now:",
            message: "+ |   - empty_count   |"
        ),
    ]
}
