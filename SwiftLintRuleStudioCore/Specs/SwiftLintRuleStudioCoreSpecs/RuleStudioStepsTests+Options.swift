import Foundation

/// The scenarios about the options Rule Detail offers that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let printed = """
            Given the .swiftlint.yml:
              \"""
              line_length:
                warning: 130
              \"""
            And SwiftLint prints these options of line_length:
              \"""
              line_length:
                warning: 120
                ignores_urls: false
                excluded_lines_patterns: []
              \"""

        """

    nonisolated private static let offers = "Rule Detail offers these options of line_length:"
    nonisolated private static let settings = "the user saves these settings of line_length:"

    nonisolated static let choosingOptions: [FailingCase] = [
        FailingCase(
            testDescription: "options SwiftLint wasn't asked for",
            steps: printed + "    Then Rule Detail offers no options of todo\n",
            failingStep: "Rule Detail offers no options of todo",
            message: "The app doesn't know the options of todo"
        ),
        FailingCase(
            testDescription: "no options of a rule that has some",
            steps: printed + "    Then Rule Detail offers no options of line_length\n",
            failingStep: "Rule Detail offers no options of line_length",
            message: "Rule Detail shows warning; ignores_urls; excluded_lines_patterns."
        ),
        FailingCase(
            testDescription: "the default said to be the value, beside a file with another",
            steps: printed + """
                    Then \(offers)
                      | option                  | control | value | default |
                      | warning                 | number  | 120   | 120     |
                      | ignores_urls            | switch  | false | false   |
                      | excluded_lines_patterns | list    | []    | []      |

                """,
            failingStep: offers,
            message: "| warning                 | number  | 130   | 120     |"
        ),
        FailingCase(
            testDescription: "one option left out of the table",
            steps: printed + """
                    Then \(offers)
                      | option       | control | value | default |
                      | warning      | number  | 130   | 120     |
                      | ignores_urls | switch  | false | false   |

                """,
            failingStep: offers,
            message: "excluded_lines_patterns"
        ),
        FailingCase(
            testDescription: "an option the form doesn't have",
            steps: printed + """
                    When \(settings)
                      | setting | value |
                      | error   | 200   |

                """,
            failingStep: settings,
            message: "Rule Detail doesn't offer the option error."
        ),
        FailingCase(
            testDescription: "an error level left out of the file said to be the default",
            steps: """
                    Given the .swiftlint.yml:
                      \"""
                      file_length: 300
                      \"""
                    And SwiftLint prints these options of file_length:
                      \"""
                      file_length:
                        warning: 400
                        error: 1000
                      \"""
                    Then Rule Detail offers these options of file_length:
                      | option  | control | value | default |
                      | warning | number  | 300   | 400     |
                      | error   | number  | 1000  | 1000    |

                """,
            failingStep: "Rule Detail offers these options of file_length:",
            message: "| error   | number  | none  | 1000    |"
        ),
        FailingCase(
            testDescription: "a level back to a default that no step gives",
            steps: """
                    Given the .swiftlint.yml:
                      \"""
                      line_length:
                        warning: 130
                        error: 180
                      \"""
                    When \(settings)
                      | setting | value |
                      | error   |       |

                """,
            failingStep: settings,
            message: "The app doesn't know the default of error"
        ),
        FailingCase(
            testDescription: "a text for a number",
            steps: printed + """
                    When \(settings)
                      | setting | value |
                      | warning | long  |

                """,
            failingStep: settings,
            message: "warning is a number in Rule Detail, which can't be long."
        ),
        FailingCase(
            testDescription: "an option set to the default it has already",
            steps: printed + """
                    When \(settings)
                      | setting      | value |
                      | ignores_urls | false |

                """,
            failingStep: settings,
            message: "The file has these settings for line_length already"
        ),
        FailingCase(
            testDescription: "a default the file has already, which a save would take out",
            steps: printed.replacingOccurrences(of: "warning: 130", with: "warning: 120") + """
                    When \(settings)
                      | setting | value |
                      | warning | 120   |

                """,
            failingStep: settings,
            message: "The file has these settings for line_length already"
        ),
        FailingCase(
            testDescription: "a default said to be written",
            steps: printed + """
                    When \(settings)
                      | setting      | value |
                      | warning      | 120   |
                      | ignores_urls | true  |
                    Then the .swiftlint.yml is now:
                      \"""
                      line_length:
                        warning: 120
                        ignores_urls: true
                      \"""

                """,
            failingStep: "the .swiftlint.yml is now:",
            message: "- |   warning: 120       |"
        ),
        FailingCase(
            testDescription: "settings of the file itself, said to come from another",
            steps: """
                    Given the .swiftlint.yml:
                      \"""
                      line_length: 100
                      \"""
                    Then Rule Detail says that team.yml has the settings of line_length

                """,
            failingStep: "Rule Detail says that team.yml has the settings of line_length",
            message: "Rule Detail says nothing of the kind."
        ),
    ]
}
