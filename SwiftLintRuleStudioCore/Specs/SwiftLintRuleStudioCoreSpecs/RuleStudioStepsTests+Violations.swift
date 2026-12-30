/// The scenarios about violations that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let reports = "the user analyzes the project, and SwiftLint reports:"
    nonisolated private static let lists = "Violations lists:"
    nonisolated private static let fails = "the app says SwiftLint fails the project: \"Too many warnings.\""

    /// Two violations of `todo` in one line, the second one suppressed.
    nonisolated private static let analyzed = """
            Given \(reports)
              | rule | at          | severity |
              | todo | A.swift:3:4 | warning  |
              | todo | A.swift:3:9 | error    |
            And the user suppresses todo at A.swift:3:9, since "Later"

        """

    nonisolated private static let opens = "the user opens the project, and the app runs SwiftLint"
    nonisolated private static let failed =
        "the app says that the counts are from before, as the last analysis failed"

    /// One file, which breaks `empty_count`, a rule that is off.
    nonisolated private static let linted = """
            Given the .swiftlint.yml:
              \"""
              disabled_rules: [todo]
              \"""
            And SwiftLint has these rules:
              | rule        | kind     |
              | todo        | standard |
              | empty_count | opt-in   |
            And the project's Swift files break these rules:
              | file    | breaks      |
              | A.swift | empty_count |
            And \(opens)

        """

    nonisolated static let listing: [FailingCase] = [
        FailingCase(
            testDescription: "a violation and its mark, left out",
            steps: analyzed + """
                    Then \(lists)
                      | rule | at          | mark |
                      | todo | A.swift:3:4 |      |

                """,
            failingStep: lists,
            message: "+ | todo | A.swift:3:9 | Suppressed: Later |"
        ),
        FailingCase(
            testDescription: "another reason than the user gave",
            steps: analyzed + """
                    Then \(lists)
                      | rule | at          | mark              |
                      | todo | A.swift:3:4 |                   |
                      | todo | A.swift:3:9 | Suppressed: Never |

                """,
            failingStep: lists,
            message: "+ | todo | A.swift:3:9 | Suppressed: Later |"
        ),
        FailingCase(
            testDescription: "a resolved violation, written without its mark",
            steps: analyzed + """
                    When the user marks todo at A.swift:3:4 as resolved
                    Then \(lists)
                      | rule | at          | mark              |
                      | todo | A.swift:3:4 |                   |
                      | todo | A.swift:3:9 | Suppressed: Later |

                """,
            failingStep: lists,
            message: "+ | todo | A.swift:3:4 | Resolved          |"
        ),
        FailingCase(
            testDescription: "another severity, message and time than the app has",
            steps: """
                    Given \(reports)
                      | rule | at        | message |
                      | todo | A.swift:3 | Do it   |
                    Then \(lists)
                      | rule | at        | mark | severity | message | found    |
                      | todo | A.swift:3 |      | error    | Done    | 10:00:00 |

                """,
            failingStep: lists,
            message: "+ | todo | A.swift:3 |      | warning  | Do it   | 09:00:00 |"
        ),
        FailingCase(
            testDescription: "a column the list doesn't have",
            steps: analyzed + """
                    Then \(lists)
                      | rule | at | mark | colour |

                """,
            failingStep: lists,
            message: "They have to be rule, at, mark, then any of severity, message, found."
        ),
        FailingCase(
            testDescription: "a list with violations, called empty",
            steps: analyzed + "    Then Violations lists nothing\n",
            failingStep: "Violations lists nothing",
            message: "Violations shows todo: A.swift:3:4; todo: A.swift:3:9."
        ),
        FailingCase(
            testDescription: "a failed analysis, where SwiftLint finished",
            steps: linted + "    Then \(failed)\n",
            failingStep: failed,
            message: "The last analysis didn't fail"
        ),
        FailingCase(
            testDescription: "a count from before a change",
            steps: linted + """
                    When the user turns on the opt-in rule empty_count
                    Then Rule Detail shows "0" for the violations of empty_count

                """,
            failingStep: "Rule Detail shows \"0\" for the violations of empty_count",
            message: "1"
        ),
        FailingCase(
            testDescription: "a config that the stand-in for SwiftLint can't go by, taken for a failure of SwiftLint",
            steps: linted.replacing("disabled_rules: [todo]", with: "excluded: [\"**/Pods\"]")
                + "    Then \(failed)\n",
            failingStep: failed,
            message: "The specs' stand-in for SwiftLint doesn't do patterns"
        ),
        FailingCase(
            testDescription: "an app that is running already, opened",
            steps: linted + "    When \(opens)\n",
            failingStep: opens,
            message: "The app is running already"
        ),
    ]

    nonisolated static let counting: [FailingCase] = [
        FailingCase(
            testDescription: "another count of errors than the Dashboard has",
            steps: analyzed + "    Then the Dashboard shows 1 for Errors and 1 for Warnings\n",
            failingStep: "the Dashboard shows 1 for Errors and 1 for Warnings",
            message: "Errors"
        ),
        FailingCase(
            testDescription: "another count of warnings than the Dashboard has",
            steps: analyzed + "    Then the Dashboard shows 0 for Errors and 2 for Warnings\n",
            failingStep: "the Dashboard shows 0 for Errors and 2 for Warnings",
            message: "Warnings"
        ),
        FailingCase(
            testDescription: "a project that isn't analyzed, called clean",
            steps: "    Then the Dashboard shows 0 for Errors and 0 for Warnings\n",
            failingStep: "the Dashboard shows 0 for Errors and 0 for Warnings",
            message: "—"
        ),
        FailingCase(
            testDescription: "a count that includes a suppressed violation",
            steps: analyzed + "    Then Rule Detail shows \"2\" for the violations of todo\n",
            failingStep: "Rule Detail shows \"2\" for the violations of todo",
            message: "Current Violations"
        ),
        FailingCase(
            testDescription: "an analyzed project, called not analyzed",
            steps: analyzed + "    Then Rule Detail shows \"Not analyzed yet\" for the violations of todo\n",
            failingStep: "Rule Detail shows \"Not analyzed yet\" for the violations of todo",
            message: "Current Violations"
        ),
        FailingCase(
            testDescription: "a warning_threshold that isn't reached",
            steps: analyzed + "    Then \(fails)\n",
            failingStep: fails,
            message: "The app doesn't say that SwiftLint fails the project"
        ),
        FailingCase(
            testDescription: "a warning_threshold that is reached",
            steps: """
                    Given \(reports)
                      | rule              | at | severity | message            |
                      | warning_threshold |    | error    | Too many warnings. |
                    Then the app doesn't say SwiftLint fails the project

                """,
            failingStep: "the app doesn't say SwiftLint fails the project",
            message: "The app says SwiftLint fails the project: Too many warnings."
        ),
    ]

    nonisolated static let marking: [FailingCase] = [
        FailingCase(
            testDescription: "a mark for a line with two of the rule's violations",
            steps: analyzed + "    When the user marks todo at A.swift:3 as resolved\n",
            failingStep: "the user marks todo at A.swift:3 as resolved",
            message: "Violations lists 2 of todo at A.swift:3: the step has to give the column too"
        ),
        FailingCase(
            testDescription: "a mark for a violation the list doesn't have",
            steps: analyzed + "    When the user marks todo at A.swift:4 as resolved\n",
            failingStep: "the user marks todo at A.swift:4 as resolved",
            message: "Violations lists no todo at A.swift:4"
        ),
        FailingCase(
            testDescription: "a violation unsuppressed that isn't suppressed",
            steps: analyzed + "    When the user unsuppresses todo at A.swift:3:4\n",
            failingStep: "the user unsuppresses todo at A.swift:3:4",
            message: "The todo at A.swift:3:4 isn't suppressed"
        ),
        FailingCase(
            testDescription: "a violation reopened that isn't resolved",
            steps: analyzed + "    When the user reopens todo at A.swift:3:4\n",
            failingStep: "the user reopens todo at A.swift:3:4",
            message: "The todo at A.swift:3:4 isn't resolved"
        ),
        FailingCase(
            testDescription: "a line that is two lines of code",
            steps: """
                    Given \(reports)
                      | rule | at          | code      |
                      | todo | A.swift:3:4 | // TODO 1 |
                      | todo | A.swift:3:9 | // TODO 2 |

                """,
            failingStep: reports,
            message: "A.swift:3 can't be // TODO 1 and // TODO 2"
        ),
        FailingCase(
            testDescription: "a place with no line",
            steps: analyzed + "    When the user marks todo at A.swift as resolved\n",
            failingStep: "the user marks todo at A.swift as resolved",
            message: "\"A.swift\" is no place in a file"
        ),
        FailingCase(
            testDescription: "a severity SwiftLint doesn't have",
            steps: """
                    Given \(reports)
                      | rule | at        | severity |
                      | todo | A.swift:3 | warnin   |

                """,
            failingStep: reports,
            message: "SwiftLint has no severity warnin"
        ),
        FailingCase(
            testDescription: "a report of no violations, written as a table",
            steps: """
                    Given \(reports)
                      | rule | at |

                """,
            failingStep: reports,
            message: "The table lists no violations"
        ),
    ]
}
