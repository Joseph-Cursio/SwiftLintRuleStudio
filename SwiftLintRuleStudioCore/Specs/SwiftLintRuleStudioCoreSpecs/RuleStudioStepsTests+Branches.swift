/// The scenarios about Branch Diff that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let rules = """
            Given SwiftLint has these rules:
              | rule        | kind     |
              | force_cast  | standard |
              | empty_count | opt-in   |

        """

    nonisolated private static let repository = """
            Given the project is a git repository, on the branch main

        """

    /// Turns `empty_count` on, as the file `config` gives does, and leaves `force_cast` on, which that one turns off.
    nonisolated private static let release = """
            Given the branch release has this .swiftlint.yml:
              \"""
              opt_in_rules: [empty_count]
              \"""

        """

    nonisolated private static let compared = rules + repository + release + config

    nonisolated private static let noDifferences = "Branch Diff with release shows no differences"
    nonisolated private static let notInGit = "Branch Diff says the project is not in a git repository"
    nonisolated private static let missing = "Branch Diff can't compare with release: \"No .swiftlint.yml found\""

    nonisolated static let branches: [[FailingCase]] = [offering, comparingBranches]

    nonisolated private static let offering: [FailingCase] = [
        FailingCase(
            testDescription: "the current branch among those offered",
            steps: repository + release + """
                    Then Branch Diff offers:
                      | section  | name    |
                      | Branches | main    |
                      | Branches | release |

                """,
            failingStep: "Branch Diff offers:",
            message: "- | Branches | main    |"
        ),
        FailingCase(
            testDescription: "another branch as the current one",
            steps: repository + release + "    Then Branch Diff shows release as the current branch\n",
            failingStep: "Branch Diff shows release as the current branch",
            message: "The current branch"
        ),
        FailingCase(
            testDescription: "a branch checked out, said not to be",
            steps: repository + "    Then Branch Diff says no branch is checked out\n",
            failingStep: "Branch Diff says no branch is checked out",
            message: "Branch Diff shows the current branch, main."
        ),
        FailingCase(
            testDescription: "a project in git, said not to be",
            steps: repository + "    Then \(notInGit)\n",
            failingStep: notInGit,
            message: "Branch Diff shows the current branch, main."
        ),
        FailingCase(
            testDescription: "a branch without a repository",
            steps: release,
            failingStep: "the branch release has this .swiftlint.yml:",
            message: "No git repository yet"
        ),
        FailingCase(
            testDescription: "a second repository",
            steps: repository + "    Given the project is a folder in a git repository, on the branch main\n",
            failingStep: "the project is a folder in a git repository, on the branch main",
            message: "The project is in a git repository already."
        ),
        FailingCase(
            testDescription: "a file outside the repository",
            steps: repository + """
                    Given the branch release has this ../team.yml:
                      \"""
                      reporter: json
                      \"""

                """,
            failingStep: "the branch release has this ../team.yml:",
            message: "../team.yml is outside the git repository."
        ),
        FailingCase(
            testDescription: "a tag checked out that isn't there",
            steps: repository + "    Given the tag 1.0 is checked out\n",
            failingStep: "the tag 1.0 is checked out",
            message: "git update-ref failed"
        ),
    ]

    nonisolated private static let comparingBranches: [FailingCase] = [
        FailingCase(
            testDescription: "a comparison with a branch, with the sides swapped",
            steps: compared + """
                    Then Branch Diff with release shows:
                      | section                         | rule       | line |
                      | Runs Only on the Current Branch | force_cast |      |

                """,
            failingStep: "Branch Diff with release shows:",
            message: "+ | Runs Only on release            | force_cast |"
        ),
        FailingCase(
            testDescription: "a difference from a branch, said to be none",
            steps: compared + "    Then \(noDifferences)\n",
            failingStep: noDifferences,
            message: "Branch Diff shows Runs Only on release: force_cast."
        ),
        FailingCase(
            testDescription: "a comparison with a branch that isn't there",
            steps: rules + repository + config + "    Then \(noDifferences)\n",
            failingStep: noDifferences,
            message: "Branch Diff doesn't offer release"
        ),
        FailingCase(
            testDescription: "a comparison with a branch before the app knows any rules",
            steps: repository + release + config + "    Then \(noDifferences)\n",
            failingStep: noDifferences,
            message: "The app knows no rules yet"
        ),
        FailingCase(
            testDescription: "a comparison that works, said not to",
            steps: compared + "    Then \(missing)\n",
            failingStep: missing,
            message: "Branch Diff compares the two, and finds 1 differences."
        ),
        FailingCase(
            testDescription: "another message than the app's",
            steps: rules + repository + config + """
                    And the branch release has this README.md:
                      \"""
                      Nothing yet.
                      \"""

                """ + "    Then \(missing)\n",
            failingStep: missing,
            message: "No .swiftlint.yml found on branch 'release'."
        ),
    ]
}
