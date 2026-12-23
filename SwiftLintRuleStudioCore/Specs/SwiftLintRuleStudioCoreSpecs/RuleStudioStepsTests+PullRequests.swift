/// The scenarios about the comment for a pull request that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let rules = """
            Given SwiftLint has these rules:
              | rule        | kind     |
              | force_cast  | standard |
              | empty_count | opt-in   |

        """

    nonisolated private static let turnedOn = rules + config + """
            When the .swiftlint.yml becomes:
              \"""
              opt_in_rules: [empty_count]
              \"""

        """

    nonisolated static let commenting: [FailingCase] = [
        FailingCase(
            testDescription: "a comment with another text",
            steps: turnedOn + """
                    Then Copy for PR copies:
                      \"""
                      *No changes to what SwiftLint checks.*
                      \"""

                """,
            failingStep: "Copy for PR copies:",
            message: "+ | - **1** rule(s) turned on"
        ),
        FailingCase(
            testDescription: "a comment on no change",
            steps: rules + config + "    Then GitHub shows \"Summary\" in the comment\n",
            failingStep: "GitHub shows \"Summary\" in the comment",
            message: "The .swiftlint.yml hasn't changed"
        ),
        FailingCase(
            testDescription: "part of a line of the comment",
            steps: turnedOn + "    Then GitHub shows \"rule(s) turned on\" in the comment\n",
            failingStep: "GitHub shows \"rule(s) turned on\" in the comment",
            message: "| 1 rule(s) turned on |"
        ),
        FailingCase(
            testDescription: "a rule in the comment without its link",
            steps: turnedOn + """
                    Then the comment links these rules:
                      | rule       | page |
                      | force_cast |      |

                """,
            failingStep: "the comment links these rules:",
            message: "+ | force_cast | https://realm.github.io/SwiftLint/force_cast.html |"
        ),
    ]
}
