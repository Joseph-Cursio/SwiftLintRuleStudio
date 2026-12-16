import Gherkin
import Testing

/// The step definitions themselves. Each failing scenario here says something false about the config, or asks in a way
/// the step can't answer, so the step must fail: if it passed, a feature that said the same would pass too, and the
/// documentation would be wrong unnoticed. The one that passes shows the step doesn't just always fail.
struct RuleStudioStepsTests {
    nonisolated struct FailingCase: CustomTestStringConvertible {
        let testDescription: String
        /// The scenario's steps, indented as under `Scenario:`.
        let steps: String
        /// The text of the step that must stop it.
        let failingStep: String
        /// Words its failure must hold.
        let message: String
    }

    /// Turns the standard rule `force_cast` off and the opt-in rule `empty_count` on.
    nonisolated private static let config = """
            Given the .swiftlint.yml:
              \"""
              disabled_rules: [force_cast]
              opt_in_rules: [empty_count]
              \"""

        """

    /// Lists a rule under opt_in_rules beside only_rules.
    nonisolated private static let clash = """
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

    nonisolated private static let runs = "these rules run or not:"

    nonisolated static let failing: [FailingCase] = [
        FailingCase(
            testDescription: "a rule that is off, written as running",
            steps: config + """
                    Then these rules run or not:
                      | rule        | kind     | runs |
                      | force_cast  | standard | yes  |
                      | empty_count | opt-in   | yes  |

                """,
            failingStep: runs,
            message: "+ | force_cast  | standard | no   |"
        ),
        FailingCase(
            testDescription: "a rule that runs, written as off",
            steps: config + """
                    Then these rules run or not:
                      | rule        | kind     | runs |
                      | force_cast  | standard | no   |
                      | empty_count | opt-in   | no   |

                """,
            failingStep: runs,
            message: "+ | empty_count | opt-in   | yes  |"
        ),
        FailingCase(
            testDescription: "a rule no list names, given the wrong kind",
            steps: config + """
                    Then these rules run or not:
                      | rule          | kind     | runs |
                      | unused_import | standard | no   |

                """,
            failingStep: runs,
            message: "+ | unused_import | standard | yes  |"
        ),
        FailingCase(
            testDescription: "an analyzer rule that only opt_in_rules names",
            steps: config + """
                    Then these rules run or not:
                      | rule        | kind     | runs |
                      | empty_count | analyzer | yes  |

                """,
            failingStep: runs,
            message: "+ | empty_count | analyzer | no   |"
        ),
        FailingCase(
            testDescription: "an answer that is neither yes nor no",
            steps: config + """
                    Then these rules run or not:
                      | rule       | kind     | runs  |
                      | force_cast | standard | never |

                """,
            failingStep: runs,
            message: "the rows differ"
        ),
        FailingCase(
            testDescription: "a kind that doesn't exist",
            steps: config + """
                    Then these rules run or not:
                      | rule        | kind   | runs |
                      | empty_count | opt in | yes  |

                """,
            failingStep: runs,
            message: "\"opt in\" is no kind of rule"
        ),
        FailingCase(
            testDescription: "a column the step doesn't know",
            steps: config + """
                    Then these rules run or not:
                      | rule        | kind   | severity |
                      | empty_count | opt-in | warning  |

                """,
            failingStep: runs,
            message: "They have to be rule, kind, runs."
        ),
        FailingCase(
            testDescription: "a table with no rules",
            steps: config + """
                    Then these rules run or not:
                      | rule | kind | runs |

                """,
            failingStep: runs,
            message: "The table lists no rules"
        ),
        FailingCase(
            testDescription: "rules asked about with no config",
            steps: """
                    Then these rules run or not:
                      | rule       | kind     | runs |
                      | force_cast | standard | yes  |

                """,
            failingStep: runs,
            message: "No .swiftlint.yml yet"
        ),
        FailingCase(
            testDescription: "a config that isn't YAML",
            steps: """
                    Given the .swiftlint.yml:
                      \"""
                      disabled_rules: [force_cast
                      \"""

                """,
            failingStep: "the .swiftlint.yml:",
            message: "The app can't read the .swiftlint.yml"
        ),
        FailingCase(
            testDescription: "a file SwiftLint reads, said to be ignored",
            steps: config + """
                    Then the app warns that SwiftLint ignores the file

                """,
            failingStep: "the app warns that SwiftLint ignores the file",
            message: "The app finds nothing to repair."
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

    @Test(arguments: failing)
    func theStepFails(_ failingCase: FailingCase) async throws {
        let result = try await Self.run(failingCase.steps)
        let failure = try #require(result.failure, "It passed: \(result.steps.map(\.step.text))")
        #expect(failure.step.text == failingCase.failingStep)
        guard case let .failed(message) = failure.status else {
            Issue.record("Expected the step to fail, but it is \(failure.status).")
            return
        }
        #expect(message.contains(failingCase.message), "\(message)")
    }

    @Test
    func aTrueScenarioPasses() async throws {
        let result = try await Self.run(Self.config + """
                Then these rules run or not:
                  | rule        | kind     | runs |
                  | force_cast  | standard | no   |
                  | empty_count | opt-in   | yes  |

            """)
        #expect(result.passed, "\(String(describing: result.failure))")
    }

    private static func run(_ steps: String) async throws -> ScenarioResult {
        let source = "Feature: F\n  Scenario: S\n" + steps
        let pickle = try #require(PickleCompiler.compile(GherkinParser.parse(source, uri: "steps.feature")).first)
        return await ScenarioRunner(registry: try RuleStudioSteps.registry()) { RuleStudioWorld() }.run(pickle)
    }
}
