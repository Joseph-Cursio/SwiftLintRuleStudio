/// The scenarios about projects and unsaved changes that a step must fail.
extension RuleStudioStepsTests {
    /// Project has force_cast off in its .swiftlint.yml, and Other has no file.
    nonisolated private static let opened = """
            Given these Swift projects:
              | folder  |
              | Project |
              | Other   |
            And the .swiftlint.yml:
              \"""
              disabled_rules: [force_cast]
              \"""
            And the user opens Project

        """

    nonisolated private static let edited = opened
        + "    When the user turns off the standard rule todo, without saving\n"

    nonisolated static let workspaces: [[FailingCase]] = [opening, listingRecent, leaving, editing, warning]

    nonisolated private static let opening: [FailingCase] = [
        FailingCase(
            testDescription: "a folder said to open that doesn't",
            steps: """
                    Then the app opens a folder with only this file in it or not:
                      | file      | opens |
                      | A.swift   | yes   |
                      | README.md | yes   |

                """,
            failingStep: "the app opens a folder with only this file in it or not:",
            message: "+ | README.md | no    |"
        ),
        FailingCase(
            testDescription: "a folder the app refused, which no step asked about",
            steps: opened + """
                    And the folder Notes has only the file todo.txt
                    When the user opens Notes
                    Then the app has Project open

                """,
            failingStep: "the app has Project open",
            message: "The app can't open Notes: The selected folder"
        ),
        FailingCase(
            testDescription: "a file looked at after a folder the app refused",
            steps: opened + """
                    And the folder Notes has only the file todo.txt
                    When the user opens Notes
                    Then the .swiftlint.yml is now:
                      \"""
                      disabled_rules: [force_cast]
                      \"""

                """,
            failingStep: "the .swiftlint.yml is now:",
            message: "The app can't open Notes: The selected folder"
        ),
        FailingCase(
            testDescription: "another message than the app gives",
            steps: opened + """
                    And the folder Other is moved away
                    When the user opens Other
                    Then the app can't open Other: "It is gone."

                """,
            failingStep: "the app can't open Other: \"It is gone.\"",
            message: "What the app says"
        ),
        FailingCase(
            testDescription: "a refusal of a folder that opened",
            steps: opened + "    Then the app can't open Project: \"No.\"\n",
            failingStep: "the app can't open Project: \"No.\"",
            message: "The app opened every folder."
        ),
        FailingCase(
            testDescription: "another project than the open one",
            steps: opened + "    Then the app has Other open\n",
            failingStep: "the app has Other open",
            message: "The open project"
        ),
        FailingCase(
            testDescription: "no project open, when there is one",
            steps: opened + "    Then the app has no project open\n",
            failingStep: "the app has no project open",
            message: "The app has Project open."
        ),
        FailingCase(
            testDescription: "a folder with one file that has others",
            steps: opened + "    And the folder Other has only the file A.swift\n",
            failingStep: "the folder Other has only the file A.swift",
            message: "There is a folder Other already."
        ),
        FailingCase(
            testDescription: "an offer to create a file that is there",
            steps: opened + "    Then the app offers to create the .swiftlint.yml\n",
            failingStep: "the app offers to create the .swiftlint.yml",
            message: "The app doesn't offer to create the .swiftlint.yml."
        ),
        FailingCase(
            testDescription: "no offer, when the file is missing",
            steps: opened + """
                    When the user opens Other
                    Then the app doesn't offer to create the .swiftlint.yml

                """,
            failingStep: "the app doesn't offer to create the .swiftlint.yml",
            message: "The app offers to create the .swiftlint.yml."
        ),
        FailingCase(
            testDescription: "a file created over one that is there",
            steps: opened + "    When the user creates the default .swiftlint.yml\n",
            failingStep: "the user creates the default .swiftlint.yml",
            message: "since there is one"
        ),
    ]

    nonisolated private static let listingRecent: [FailingCase] = [
        FailingCase(
            testDescription: "recent projects in the wrong order",
            steps: opened + """
                    And the user opens Other
                    Then Recent Workspaces lists:
                      | folder  |
                      | Project |
                      | Other   |

                """,
            failingStep: "Recent Workspaces lists:",
            message: "Recent Workspaces"
        ),
        FailingCase(
            testDescription: "no recent projects, when there is one",
            steps: opened + "    Then Recent Workspaces lists nothing\n",
            failingStep: "Recent Workspaces lists nothing",
            message: "Recent Workspaces shows Project."
        ),
        FailingCase(
            testDescription: "a list changed where the app doesn't show it",
            steps: opened + "    When the user clears Recent Workspaces\n",
            failingStep: "the user clears Recent Workspaces",
            message: "only while no project is open"
        ),
        FailingCase(
            testDescription: "a project removed that isn't listed",
            steps: opened + """
                    When the user quits the app
                    And the user starts the app again
                    And the user removes Other from Recent Workspaces

                """,
            failingStep: "the user removes Other from Recent Workspaces",
            message: "Recent Workspaces doesn't list Other."
        ),
    ]

    nonisolated private static let leaving: [FailingCase] = [
        FailingCase(
            testDescription: "another project opened as if nothing were unsaved",
            steps: edited + "    And the user opens Other\n",
            failingStep: "the user opens Other",
            message: "The app asked about unsaved changes: todo."
        ),
        FailingCase(
            testDescription: "the app quit by an older step as if nothing were unsaved",
            steps: edited + "    And the user quits the app and opens the project again\n",
            failingStep: "the user quits the app and opens the project again",
            message: "The app asked about unsaved changes: todo."
        ),
        FailingCase(
            testDescription: "other projects opened as if nothing were unsaved, in an app an analysis started",
            steps: """
                    Given the .swiftlint.yml:
                      \"""
                      disabled_rules: [force_cast]
                      \"""
                    And the user analyzes the project, and SwiftLint reports nothing
                    When the user turns off the standard rule todo, without saving
                    And the user opens 2 other projects, then this one again

                """,
            failingStep: "the user opens 2 other projects, then this one again",
            message: "The app asked about unsaved changes: todo."
        ),
        FailingCase(
            testDescription: "a rule changed in an app that has quit",
            steps: opened + """
                    When the user quits the app
                    And the user turns off the standard rule todo

                """,
            failingStep: "the user turns off the standard rule todo",
            message: "The app isn't running"
        ),
        FailingCase(
            testDescription: "an answer to a question the app didn't ask",
            steps: opened + "    When the user opens Other, and answers \"Save\"\n",
            failingStep: "the user opens Other, and answers \"Save\"",
            message: "The app asked nothing"
        ),
        FailingCase(
            testDescription: "an answer the app doesn't offer",
            steps: edited + "    And the user quits the app, and answers \"Later\"\n",
            failingStep: "the user quits the app, and answers \"Later\"",
            message: "The app offers Save, Don't Save and Cancel."
        ),
        FailingCase(
            testDescription: "a question about other changes",
            steps: edited + """
                    And the user opens Other, and answers "Cancel"
                    Then the app asked about these changes to Project:
                      | change     |
                      | force_cast |

                """,
            failingStep: "the app asked about these changes to Project:",
            message: "+ | todo       |"
        ),
        FailingCase(
            testDescription: "a question about another project",
            steps: edited + """
                    And the user opens Other, and answers "Save"
                    Then the app asked about these changes to Other:
                      | change |
                      | todo   |

                """,
            failingStep: "the app asked about these changes to Other:",
            message: "The project the app asked about"
        ),
        FailingCase(
            testDescription: "a question where there was none",
            steps: opened + """
                    When the user opens Other
                    Then the app asked about these changes to Project:
                      | change |
                      | todo   |

                """,
            failingStep: "the app asked about these changes to Project:",
            message: "The app asked nothing."
        ),
        FailingCase(
            testDescription: "a project looked for in an app that has quit",
            steps: opened + """
                    When the user quits the app
                    Then the app has Project open

                """,
            failingStep: "the app has Project open",
            message: "The app isn't running"
        ),
        FailingCase(
            testDescription: "a second start of an app that couldn't quit",
            steps: edited + """
                    And the user quits the app, and answers "Cancel"
                    And the user starts the app again

                """,
            failingStep: "the user starts the app again",
            message: "The app is running already"
        ),
    ]

    nonisolated private static let editing: [FailingCase] = [
        FailingCase(
            testDescription: "a rule turned off, without saving, that is off",
            steps: opened + "    When the user turns off the standard rule force_cast, without saving\n",
            failingStep: "the user turns off the standard rule force_cast, without saving",
            message: "The app shows force_cast as off already."
        ),
        FailingCase(
            testDescription: "a rule turned off twice, without saving",
            steps: edited + "    And the user turns off the standard rule todo, without saving\n",
            failingStep: "the user turns off the standard rule todo, without saving",
            message: "todo has an unsaved change already."
        ),
        FailingCase(
            testDescription: "a change saved that isn't there",
            steps: edited + "    And the user saves the change to line_length\n",
            failingStep: "the user saves the change to line_length",
            message: "Rule Detail has no unsaved change to line_length."
        ),
        FailingCase(
            testDescription: "a repair previewed for a file that needs none",
            steps: opened + "    When the user previews the repair, without saving\n",
            failingStep: "the user previews the repair, without saving",
            message: "The app finds nothing to repair"
        ),
        FailingCase(
            testDescription: "a change that couldn't be saved, which no step asked about",
            steps: opened + """
                    And the .swiftlint.yml becomes:
                      \"""
                      only_rules: [todo]
                      \"""
                    When the user turns off the standard rule todo, without saving
                    And the user opens Other, and answers "Save"
                    Then the app has Project open

                """,
            failingStep: "the app has Project open",
            message: "The app refused the change"
        ),
        FailingCase(
            testDescription: "another text than the file has",
            steps: opened + """
                    Then the file Package.swift is still:
                      \"""
                      // Nothing
                      \"""

                """,
            failingStep: "the file Package.swift is still:",
            message: "+ | // swift-tools-version: 6.0 |"
        ),
    ]

    /// Project has a custom rule named like SwiftLint's `todo`.
    nonisolated private static let clashing = """
            Given SwiftLint has these rules:
              | rule       | kind     |
              | force_cast | standard |
              | todo       | standard |
            And these Swift projects:
              | folder  |
              | Project |
            And the .swiftlint.yml:
              \"""
              custom_rules: {todo: {regex: later}}
              \"""

        """

    nonisolated private static let warns = "the app warns that these custom rules have a SwiftLint rule's name:"

    nonisolated private static let warning: [FailingCase] = [
        FailingCase(
            testDescription: "a warning about a custom rule, with another rule",
            steps: clashing + """
                    When the user opens Project
                    Then \(warns)
                      | rule       |
                      | force_cast |

                """,
            failingStep: warns,
            message: "+ | todo"
        ),
        FailingCase(
            testDescription: "a warning about a custom rule, said not to be there",
            steps: clashing + """
                    When the user opens Project
                    Then the app warns about no custom rule

                """,
            failingStep: "the app warns about no custom rule",
            message: "todo"
        ),
        FailingCase(
            testDescription: "no warning about a custom rule with no project open",
            steps: clashing + "    Then the app warns about no custom rule\n",
            failingStep: "the app warns about no custom rule",
            message: "The app has no project open."
        ),
        FailingCase(
            testDescription: "a warning dismissed that isn't there",
            steps: clashing + """
                    When the user opens Project
                    And the user dismisses the warning about custom rules
                    And the user dismisses the warning about custom rules

                """,
            failingStep: "the user dismisses the warning about custom rules",
            message: "The app warns about no custom rule, so there is nothing to dismiss."
        ),
    ]
}
