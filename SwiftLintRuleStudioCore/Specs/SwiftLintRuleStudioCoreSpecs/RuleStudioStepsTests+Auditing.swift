/// The scenarios about Rule Audit that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let rules = """
            Given SwiftLint has these rules:
              | rule        | kind     |
              | force_cast  | standard |
              | todo        | standard |
              | empty_count | opt-in   |

        """

    /// Turns `force_cast` off, which one file breaks. The opt-in rule `empty_count` is off too, and no file breaks it.
    nonisolated private static let project = rules + """
            And the file .swiftlint.yml:
              \"""
              disabled_rules: [force_cast]
              \"""
            And the project's Swift files break these rules:
              | file    | breaks     |
              | A.swift | force_cast |

        """

    nonisolated private static let breaks = "the project's Swift files break these rules:"
    nonisolated private static let shows = "Rule Audit shows:"

    nonisolated static let auditing: [FailingCase] = [
        FailingCase(
            testDescription: "a rule with violations, called safe",
            steps: project + """
                    Then \(shows)
                      | rule        | violations | files | safe |
                      | force_cast  | 0          |       | yes  |
                      | empty_count | 0          |       | yes  |

                """,
            failingStep: shows,
            message: "+ | force_cast  | 1          | A.swift | no   |"
        ),
        FailingCase(
            testDescription: "a rule that is off, left out",
            steps: project + """
                    Then \(shows)
                      | rule       | violations | files   | safe |
                      | force_cast | 1          | A.swift | no   |

                """,
            failingStep: shows,
            message: "+ | empty_count | 0"
        ),
        FailingCase(
            testDescription: "a simulation that failed, called safe",
            steps: project + """
                    And the file .swiftlint.yml:
                      \"""
                      disabled_rules: [force_cast
                      \"""
                    Then \(shows)
                      | rule        | violations | files | safe |
                      | empty_count | 0          |       | yes  |

                """,
            failingStep: shows,
            message: "+ | empty_count | Failed     |       | no   |"
        ),
        FailingCase(
            testDescription: "another reason than the app gives",
            steps: project + """
                    And the file .swiftlint.yml:
                      \"""
                      disabled_rules: [force_cast
                      \"""
                    Then Rule Audit says about empty_count:
                      \"""
                      Something went wrong.
                      \"""

                """,
            failingStep: "Rule Audit says about empty_count:",
            message: "isn't valid YAML. Fix that to simulate."
        ),
        FailingCase(
            testDescription: "a reason for a rule that was counted",
            steps: project + """
                    Then Rule Audit says about force_cast:
                      \"""
                      Something went wrong.
                      \"""

                """,
            failingStep: "Rule Audit says about force_cast:",
            message: "Rule Audit's simulation of force_cast didn't fail"
        ),
        FailingCase(
            testDescription: "a reason for a rule that is on",
            steps: project + """
                    Then Rule Audit says about todo:
                      \"""
                      Something went wrong.
                      \"""

                """,
            failingStep: "Rule Audit says about todo:",
            message: "Rule Audit has nothing about todo"
        ),
        FailingCase(
            testDescription: "a file that breaks a rule SwiftLint doesn't have",
            steps: rules + """
                    And \(breaks)
                      | file    | breaks    |
                      | A.swift | forcecast |

                """,
            failingStep: breaks,
            message: "A.swift breaks forcecast, which isn't one of SwiftLint's rules here"
        ),
        FailingCase(
            testDescription: "an audit of a project with no Swift files",
            steps: rules + """
                    Then \(shows)
                      | rule | violations | files | safe |

                """,
            failingStep: shows,
            message: "No Swift files yet"
        ),
        FailingCase(
            testDescription: "an audit after a change the app refused",
            steps: rules + """
                    And the .swiftlint.yml:
                      \"""
                      only_rules: [todo]
                      \"""
                    And \(breaks)
                      | file    | breaks |
                      | A.swift | todo   |
                    When the user turns off the standard rule todo
                    Then \(shows)
                      | rule        | violations | files | safe |
                      | force_cast  | 0          |       | yes  |
                      | empty_count | 0          |       | yes  |

                """,
            failingStep: shows,
            message: "The app refused the change: Turning off todo"
        ),
        FailingCase(
            testDescription: "an exclusion the stand-in for SwiftLint can't match",
            steps: project + """
                    And the file .swiftlint.yml:
                      \"""
                      excluded: ["*.swift"]
                      \"""
                    Then \(shows)
                      | rule        | violations | files | safe |
                      | empty_count | Failed     |       | no   |

                """,
            failingStep: shows,
            message: "The specs' stand-in for SwiftLint doesn't do patterns, such as *.swift"
        ),
    ]
}
