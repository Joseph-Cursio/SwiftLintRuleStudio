/// The scenarios about a rule's severity and options that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let limits = """
            Given the .swiftlint.yml:
              \"""
              line_length:
                warning: 120
                severity: error
              \"""

        """

    nonisolated private static let off = """
            Given the .swiftlint.yml:
              \"""
              disabled_rules:
                - todo
              \"""

        """

    nonisolated private static let severityOfTodo = "the user sets the severity of todo to error"
    nonisolated private static let leavesOut = "the app leaves out these rules, since they are off:"
    nonisolated private static let settings = "the user saves these settings of line_length:"

    nonisolated static let saving: [FailingCase] = [
        FailingCase(
            testDescription: "a severity that doesn't exist",
            steps: limits + "    When the user sets the severity of line_length to fatal\n",
            failingStep: "the user sets the severity of line_length to fatal",
            message: "\"fatal\" is no severity. It is warning or error."
        ),
        FailingCase(
            testDescription: "the severity the rule has already",
            steps: limits + "    When the user sets the severity of line_length to error\n",
            failingStep: "the user sets the severity of line_length to error",
            message: "The file has these settings for line_length already"
        ),
        FailingCase(
            testDescription: "a severity for a rule that is off, which no step says is left out",
            steps: off + """
                    When \(severityOfTodo)
                    Then the app finds nothing to repair

                """,
            failingStep: "the app finds nothing to repair",
            message: "The app left out rules that are off: todo"
        ),
        FailingCase(
            testDescription: "another rule said to be left out",
            steps: off + """
                    When \(severityOfTodo)
                    Then \(leavesOut)
                      | rule       |
                      | force_cast |

                """,
            failingStep: leavesOut,
            message: "The rules the app leaves out"
        ),
        FailingCase(
            testDescription: "a rule that is on, said to be left out",
            steps: limits + """
                    When the user sets the severity of line_length to warning
                    Then \(leavesOut)
                      | rule        |
                      | line_length |

                """,
            failingStep: leavesOut,
            message: "The app left out no rules."
        ),
        FailingCase(
            testDescription: "a severity with no config",
            steps: "    When the user sets the severity of line_length to error\n",
            failingStep: "the user sets the severity of line_length to error",
            message: "No .swiftlint.yml yet"
        ),
        FailingCase(
            testDescription: "a setting the file has already",
            steps: limits + """
                    When \(settings)
                      | setting | value |
                      | warning | 120   |

                """,
            failingStep: settings,
            message: "The file has these settings for line_length already"
        ),
        FailingCase(
            testDescription: "a list, with no options printed",
            steps: limits + """
                    When \(settings)
                      | setting                 | value  |
                      | excluded_lines_patterns | [^let] |

                """,
            failingStep: settings,
            message: "The app doesn't know what the entries of excluded_lines_patterns are"
        ),
        FailingCase(
            testDescription: "a severity that doesn't exist, among the settings",
            steps: limits + """
                    When \(settings)
                      | setting  | value |
                      | severity | fatal |

                """,
            failingStep: settings,
            message: "\"fatal\" is no severity."
        ),
        FailingCase(
            testDescription: "no settings",
            steps: limits + """
                    When \(settings)
                      | setting | value |

                """,
            failingStep: settings,
            message: "The table lists no settings."
        ),
        FailingCase(
            testDescription: "settings under columns the step doesn't know",
            steps: limits + """
                    When \(settings)
                      | option  | value |
                      | warning | 140   |

                """,
            failingStep: settings,
            message: "two columns, setting and value"
        ),
        FailingCase(
            testDescription: "a save that changes a line, said to leave it",
            steps: limits + """
                    When \(settings)
                      | setting | value |
                      | warning | 140   |
                    Then the .swiftlint.yml is now:
                      \"""
                      line_length:
                        warning: 120
                        severity: error
                      \"""

                """,
            failingStep: "the .swiftlint.yml is now:",
            message: "+ |   warning: 140    |"
        ),
        FailingCase(
            testDescription: "a severity the app sets, said to be refused",
            steps: limits + """
                    When the user sets the severity of line_length to warning
                    Then the app refuses, since strict.yml has the settings of line_length

                """,
            failingStep: "the app refuses, since strict.yml has the settings of line_length",
            message: "The app refused nothing."
        ),
        FailingCase(
            testDescription: "a refusal about a rule's settings, said to be about another rule",
            steps: """
                    Given the file strict.yml:
                      \"""
                      force_cast: warning
                      \"""
                    And the .swiftlint.yml:
                      \"""
                      child_config: strict.yml
                      \"""
                    When the user sets the severity of force_cast to error
                    Then the app refuses, since strict.yml has the settings of todo

                """,
            failingStep: "the app refuses, since strict.yml has the settings of todo",
            message: "The app refused for another reason: strict.yml has the settings of force_cast."
        ),
    ]
}
