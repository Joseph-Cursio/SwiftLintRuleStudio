/// The scenarios about the health score that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let scored = """
            Given SwiftLint has these rules:
              | rule       | kind     | category  |
              | force_cast | standard | idiomatic |
              | todo       | standard | lint      |
              | type_name  | standard | idiomatic |
              | attributes | opt-in   | style     |
              | unused_let | opt-in   | lint      |
              | no_fixme   | opt-in   | lint      |
              | no_print   | opt-in   | lint      |
            And the .swiftlint.yml:
              \"""
              line_length: 120
              \"""

        """

    nonisolated private static let changed = scored + "    When the user turns off the standard rule force_cast\n"

    nonisolated static let scoring: [FailingCase] = [
        FailingCase(
            testDescription: "a category SwiftLint doesn't have",
            steps: """
                Given SwiftLint has these rules:
                  | rule | kind     | category |
                  | todo | standard | comments |

            """,
            failingStep: "SwiftLint has these rules:",
            message: "\"comments\" is no category. SwiftLint has these: style, lint, metrics, performance, idiomatic."
        ),
        FailingCase(
            testDescription: "a grade that starts too low",
            steps: """
                Then health scores are graded:
                  | from | to  | grade | name       |
                  | 85   | 100 | A     | Excellent  |
                  | 75   | 84  | B     | Good       |
                  | 60   | 74  | C     | Fair       |
                  | 40   | 59  | D     | Needs Work |
                  | 0    | 39  | F     | Poor       |

            """,
            failingStep: "health scores are graded:",
            message: "+ | 90   | 100 | A     | Excellent  |"
        ),
        FailingCase(
            testDescription: "a part that moved and isn't listed",
            steps: changed + """
                Then the health score changes:
                  | part         | change |
                  | Health Score | down   |

            """,
            failingStep: "the health score changes:",
            message: "| Rules Coverage | down"
        ),
        FailingCase(
            testDescription: "a score said not to change that does",
            steps: changed + "    Then the health score doesn't change\n",
            failingStep: "the health score doesn't change",
            message: "The health score shows Health Score: down; Rules Coverage: down."
        ),
        FailingCase(
            testDescription: "a score's change with no change to the file",
            steps: scored + "    Then the health score doesn't change\n",
            failingStep: "the health score doesn't change",
            message: "The .swiftlint.yml hasn't changed, so its health score hasn't either."
        ),
        FailingCase(
            testDescription: "a recommendation with another priority",
            steps: scored + """
                Then the app recommends:
                  | priority | title                           |
                  | Low      | Configure Excluded Paths        |
                  | Medium   | Enable Recommended Opt-In Rules |

            """,
            failingStep: "the app recommends:",
            message: "+ | High     | Configure Excluded Paths"
        ),
        FailingCase(
            testDescription: "no recommendations, when there are some",
            steps: scored + "    Then the app recommends nothing\n",
            failingStep: "the app recommends nothing",
            message: "The Dashboard shows High: Configure Excluded Paths"
        ),
        FailingCase(
            testDescription: "a recommendation that says something else",
            steps: scored
                + "    Then the recommendation \"Configure Excluded Paths\" says \"Add Pods to excluded\"\n",
            failingStep: "the recommendation \"Configure Excluded Paths\" says \"Add Pods to excluded\"",
            message: "Add common paths like Pods, Carthage, or vendor to excluded"
        ),
        FailingCase(
            testDescription: "a health score when the app knows no rules",
            steps: """
                Given the .swiftlint.yml:
                  \"""
                  line_length: 120
                  \"""
                Then the app recommends nothing

            """,
            failingStep: "the app recommends nothing",
            message: "The app knows no rules yet"
        ),
    ]
}
