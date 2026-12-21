/// The scenarios about turning a rule on or off that a step must fail.
extension RuleStudioStepsTests {
    /// Turns off the only rule in only_rules, which the app refuses.
    nonisolated private static let lastRuleTurnedOff = """
            Given the .swiftlint.yml:
              \"""
              only_rules: [force_cast]
              \"""
            When the user turns off the standard rule force_cast

        """

    nonisolated static let toggling: [FailingCase] = [
        FailingCase(
            testDescription: "turning on a rule that is on",
            steps: config + """
                    When the user turns on the standard rule line_length

                """,
            failingStep: "the user turns on the standard rule line_length",
            message: "The app shows line_length as on already"
        ),
        FailingCase(
            testDescription: "turning off a rule that is off",
            steps: config + """
                    When the user turns off the opt-in rule explicit_init

                """,
            failingStep: "the user turns off the opt-in rule explicit_init",
            message: "The app shows explicit_init as off already"
        ),
        FailingCase(
            testDescription: "turning on a rule of no kind",
            steps: config + """
                    When the user turns on the optional rule explicit_init

                """,
            failingStep: "the user turns on the optional rule explicit_init",
            message: "\"optional\" is no kind of rule."
        ),
        FailingCase(
            testDescription: "rules turned off together, under columns the step doesn't know",
            steps: config + """
                    When the user turns off these rules together:
                      | rule        |
                      | line_length |

                """,
            failingStep: "the user turns off these rules together:",
            message: "The table has to have the columns rule and kind"
        ),
        FailingCase(
            testDescription: "no rules turned off together",
            steps: config + """
                    When the user turns off these rules together:
                      | rule | kind |

                """,
            failingStep: "the user turns off these rules together:",
            message: "The table lists no rules"
        ),
        FailingCase(
            testDescription: "a refusal no step asks about",
            steps: lastRuleTurnedOff + """
                    Then the app finds nothing to repair

                """,
            failingStep: "the app finds nothing to repair",
            message: "The app refused the change: Turning off force_cast would leave only_rules empty."
        ),
        FailingCase(
            testDescription: "a change the app makes, said to be refused",
            steps: config + """
                    When the user turns off the standard rule line_length
                    Then the app refuses, since only_rules would be empty

                """,
            failingStep: "the app refuses, since only_rules would be empty",
            message: "The app refused nothing."
        ),
        FailingCase(
            testDescription: "a refusal to empty only_rules, said to be about a clash",
            steps: lastRuleTurnedOff + """
                    Then the app refuses, since SwiftLint ignores the file

                """,
            failingStep: "the app refuses, since SwiftLint ignores the file",
            message: "The app refused for another reason: Turning off force_cast"
        ),
        FailingCase(
            testDescription: "a refusal about a clash, said to be about emptying only_rules",
            steps: clash + """
                    When the user turns on the standard rule line_length
                    Then the app refuses, since only_rules would be empty

                """,
            failingStep: "the app refuses, since only_rules would be empty",
            message: "The app refused for another reason: SwiftLint can't use"
        ),
        FailingCase(
            testDescription: "a refusal about a clash, said to be about a child_config",
            steps: clash + """
                    When the user turns on the standard rule line_length
                    Then the app refuses, since strict.yml decides

                """,
            failingStep: "the app refuses, since strict.yml decides",
            message: "The app refused for another reason: SwiftLint can't use"
        ),
    ]
}
