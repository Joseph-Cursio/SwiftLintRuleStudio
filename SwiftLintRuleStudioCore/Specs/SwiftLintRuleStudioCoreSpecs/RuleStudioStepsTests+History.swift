/// The scenarios about backups and Version History that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let backedUp = """
            Given the .swiftlint.yml:
              \"""
              line_length: 120
              \"""
            When each minute the user saves line_length, from 130 to 131

        """

    nonisolated static let history: [FailingCase] = historySteps + historyChecks

    nonisolated private static let historySteps: [FailingCase] = [
        FailingCase(
            testDescription: "a time that doesn't exist",
            steps: "    Given it is 09:61:00\n",
            failingStep: "it is 09:61:00",
            message: "\"09:61:00\" is no time of day, such as 09:00:05."
        ),
        FailingCase(
            testDescription: "project backups under the wrong headings",
            steps: """
                Given the project folder has these backups:
                  | file             | taken    |
                  | line_length: 120 | 09:00:00 |

            """,
            failingStep: "the project folder has these backups:",
            message: "The table has to have two columns, taken and file."
        ),
        FailingCase(
            testDescription: "saves counted downwards",
            steps: backedUp + "    When each minute the user saves line_length, from 140 to 139\n",
            failingStep: "each minute the user saves line_length, from 140 to 139",
            message: "The first number can't be larger than the last."
        ),
        FailingCase(
            testDescription: "a restore from a time with no backup",
            steps: backedUp + "    When the user restores the backup from 09:30:00\n",
            failingStep: "the user restores the backup from 09:30:00",
            message: "Version History has no backup from 09:30:00."
        ),
        FailingCase(
            testDescription: "a number of backups the app doesn't offer to keep",
            steps: backedUp + "    When the user keeps only the last 3 backups\n",
            failingStep: "the user keeps only the last 3 backups",
            message: "The app offers to keep the last 5, 10 or 20 backups."
        ),
        FailingCase(
            testDescription: "a move with no backups in the project",
            steps: backedUp + "    When the user moves the backups out of the project\n",
            failingStep: "the user moves the backups out of the project",
            message: "The project folder has no backups, so the app doesn't offer to move any."
        ),
        FailingCase(
            testDescription: "a move that the Trash stops",
            steps: backedUp + """
                Given the project folder has these backups:
                  | taken    | file            |
                  | 08:00:00 | line_length: 90 |
                And nothing can go to the Trash
                When the user moves the backups out of the project
                Then the project folder has 0 backups

            """,
            failingStep: "the project folder has 0 backups",
            message: "The number of backups in the project folder"
        ),
    ]

    nonisolated private static let historyChecks: [FailingCase] = [
        FailingCase(
            testDescription: "a backup with other text",
            steps: backedUp + """
                Then Version History lists these backups:
                  | taken    | file             |
                  | 09:02:00 | line_length: 131 |
                  | 09:01:00 | line_length: 120 |

            """,
            failingStep: "Version History lists these backups:",
            message: "+ | 09:02:00 | line_length: 130 |"
        ),
        FailingCase(
            testDescription: "no backups, when there are some",
            steps: backedUp + "    Then Version History lists no backups\n",
            failingStep: "Version History lists no backups",
            message: "line_length: 130"
        ),
        FailingCase(
            testDescription: "the wrong number of backups",
            steps: backedUp + "    Then Version History lists 3 backups\n",
            failingStep: "Version History lists 3 backups",
            message: "The number of backups"
        ),
        FailingCase(
            testDescription: "a file said not to be backed up that is",
            steps: backedUp + """
                Then Version History has a backup of these files or not:
                  | file             | listed |
                  | line_length: 120 | no     |

            """,
            failingStep: "Version History has a backup of these files or not:",
            message: "+ | line_length: 120 | yes    |"
        ),
        FailingCase(
            testDescription: "backups with no config",
            steps: "    Then Version History lists 0 backups\n",
            failingStep: "Version History lists 0 backups",
            message: "No .swiftlint.yml yet"
        ),
    ]
}
