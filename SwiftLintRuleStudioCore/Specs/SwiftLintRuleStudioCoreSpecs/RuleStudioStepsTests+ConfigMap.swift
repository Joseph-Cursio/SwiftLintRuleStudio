/// The scenarios about the Config Map that a step must fail.
extension RuleStudioStepsTests {
    /// `Tests` turns `force_cast` off, and sets paths SwiftLint ignores there.
    nonisolated private static let twoFiles = """
            Given the file .swiftlint.yml:
              \"""
              opt_in_rules: [empty_count]
              \"""
            And the file Tests/.swiftlint.yml:
              \"""
              disabled_rules: [force_cast]
              excluded: [Fixtures]
              \"""

        """

    nonisolated private static let folders = "the Config Map lists these folders:"
    nonisolated private static let shown = "the Config Map shows these settings for Tests:"
    nonisolated private static let notices = "the Config Map says about Tests/Helpers:"
    nonisolated private static let nothing = "the Config Map has nothing to say about Tests/Helpers"

    nonisolated static let mapping: [FailingCase] = [
        FailingCase(
            testDescription: "a file with no text",
            steps: "    Given the file .swiftlint.yml:\n",
            failingStep: "the file .swiftlint.yml:",
            message: "needs a doc string after it"
        ),
        FailingCase(
            testDescription: "a folder's notes, with one missing",
            steps: twoFiles + """
                    Then \(folders)
                      | folder | notes       |
                      | root   | +1 opt-in   |
                      | Tests  | -1 disabled |

                """,
            failingStep: folders,
            message: "+ | Tests  | -1 disabled, ineffective exclusions |"
        ),
        FailingCase(
            testDescription: "a map of a project with no files",
            steps: """
                    Then \(folders)
                      | folder | notes |

                """,
            failingStep: folders,
            message: "the Config Map is empty"
        ),
        FailingCase(
            testDescription: "a layer chain with a layer missing",
            steps: twoFiles + "    Then the layer chain for Tests is \"root\"\n",
            failingStep: "the layer chain for Tests is \"root\"",
            message: "actual:   root ▸ Tests"
        ),
        FailingCase(
            testDescription: "a setting said to come from the wrong file",
            steps: twoFiles + """
                    Then \(shown)
                      | rule        | state          | detail | set by |
                      | empty_count | on (opt-in)    |        | Tests  |
                      | force_cast  | off (disabled) |        | Tests  |

                """,
            failingStep: shown,
            message: "+ | empty_count | on (opt-in)    |        | root   |"
        ),
        FailingCase(
            testDescription: "a notice too few",
            steps: twoFiles + """
                    Then \(notices)
                      | notice |

                """,
            failingStep: notices,
            message: "+ | No config in this folder — it inherits from Tests. |"
        ),
        FailingCase(
            testDescription: "a notice, said to be none",
            steps: twoFiles + "    Then \(nothing)\n",
            failingStep: nothing,
            message: "The Config Map shows No config in this folder"
        ),
    ]
}
