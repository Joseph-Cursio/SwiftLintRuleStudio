Feature: Which projects the app opens, and what becomes of unsaved changes when the user leaves one
  The app has one project open at a time, and calls it a workspace. It opens the folder the user picks if there is a
  Swift project in it, and lists the folders opened before under Recent Workspaces.

  A change to a rule in Rule Detail is unsaved from when the user makes it until they save it or let it go. So is one the
  app shows a preview of, such as a repair or an import, for as long as the preview is there. Opening another project or
  quitting would lose it, so the app asks first. The answers are Save, Don't Save and Cancel.

  Saving a rule that Rule Detail turned on can also write its severity. Only the rule lists are shown here.

  A step that opens a project or quits without giving an answer fails if the app asks, so a scenario with no answer in
  it also says that nothing was asked.

  Background:
    Given these Swift projects:
      | folder  |
      | Project |
      | Other   |

  Rule: The app opens a folder with a Swift project in it

    # Of what is in a folder of the folder, only Swift files count, down to two folders deep. So a project whose Xcode
    # project and Swift files are all further down has to be opened there.
    Scenario: An Xcode project, a package or a Swift file near the top makes it one
      Then the app opens a folder with only this file in it or not:
        | file                                     | opens |
        | Package.swift                            | yes   |
        | App.xcodeproj/project.pbxproj            | yes   |
        | App.xcworkspace/contents.xcworkspacedata | yes   |
        | App.swift                                | yes   |
        | Sources/App.swift                        | yes   |
        | Sources/App/App.swift                    | yes   |
        | Sources/App/Views/App.swift              | no    |
        | iOS/App.xcodeproj/project.pbxproj        | no    |
        | README.md                                | no    |

    Scenario: Swift files that a tool put there don't count
      Then the app opens a folder with only this file in it or not:
        | file                       | opens |
        | .build/App.swift           | no    |
        | Build/App.swift            | no    |
        | Carthage/Kit/Kit.swift     | no    |
        | DerivedData/App/App.swift  | no    |
        | Pods/Kit/Kit.swift         | no    |
        | node_modules/kit/Kit.swift | no    |

    # The app looks for those names in the whole path, so it skips every file of a project that is inside such a folder:
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/288
    @wip
    Scenario: The folder a project is in doesn't matter
      Given the folder Build/Notes has only the file Sources/App.swift
      When the user opens Build/Notes
      Then the app has Notes open

    Scenario: A folder that is refused leaves the open project open
      Given the folder Notes has only the file todo.txt
      When the user opens Project
      And the user opens Notes
      Then the app can't open Notes: 'The selected folder "Notes" does not appear to be a valid Swift project workspace.'
      And the app has Project open
      And Recent Workspaces lists:
        | folder  |
        | Project |

  Rule: Recent Workspaces lists the ten projects opened last

    Scenario: The one opened last comes first, and each is there once
      Given the user opens Project
      And the user opens Other
      Then Recent Workspaces lists:
        | folder  |
        | Other   |
        | Project |
      When the user opens Project
      Then Recent Workspaces lists:
        | folder  |
        | Project |
        | Other   |

    Scenario: The eleventh takes the place of the oldest
      Given these Swift projects:
        | folder |
        | P1     |
        | P2     |
        | P3     |
        | P4     |
        | P5     |
        | P6     |
        | P7     |
        | P8     |
        | P9     |
      When the user opens these projects in turn:
        | folder  |
        | Project |
        | Other   |
        | P1      |
        | P2      |
        | P3      |
        | P4      |
        | P5      |
        | P6      |
        | P7      |
        | P8      |
        | P9      |
      Then Recent Workspaces lists:
        | folder |
        | P9     |
        | P8     |
        | P7     |
        | P6     |
        | P5     |
        | P4     |
        | P3     |
        | P2     |
        | P1     |
        | Other  |

    Scenario: The list outlasts the app, which starts with no project open
      Given the user opens Project
      And the user opens Other
      When the user quits the app
      And the user starts the app again
      Then the app has no project open
      And Recent Workspaces lists:
        | folder  |
        | Other   |
        | Project |

    Scenario: The user can take one off the list, or all of them
      Given the user opens Project
      And the user opens Other
      And the user quits the app
      And the user starts the app again
      When the user removes Other from Recent Workspaces
      Then Recent Workspaces lists:
        | folder  |
        | Project |
      When the user clears Recent Workspaces
      Then Recent Workspaces lists nothing
      When the user quits the app
      And the user starts the app again
      Then Recent Workspaces lists nothing

    Scenario: A folder that goes while the app runs stays on the list, and can't be opened
      Given the user opens Other
      And the user opens Project
      And the user quits the app
      And the user starts the app again
      When the folder Other is moved away
      And the user opens Other
      Then the app can't open Other: "The selected path is not a directory. Please select a folder containing your Swift project."
      And the app has no project open
      And Recent Workspaces lists:
        | folder  |
        | Project |
        | Other   |

    # It may be on a disk that isn't connected. What the app keeps for it, such as its violations, stays.
    Scenario: A folder that is missing when the app starts leaves the list until it is opened again
      Given the user opens Other
      And the user opens Project
      And the user quits the app
      When the folder Other is moved away
      And the user starts the app again
      Then Recent Workspaces lists:
        | folder  |
        | Project |
      When the folder Other is back
      And the user quits the app
      And the user starts the app again
      Then Recent Workspaces lists:
        | folder  |
        | Project |
      When the user opens Other
      Then Recent Workspaces lists:
        | folder  |
        | Other   |
        | Project |

  Rule: The app offers to create the .swiftlint.yml of a project that has none

    Scenario: The offer is made for the project that is open
      Given the file ../Other/.swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      When the user opens Project
      Then the app offers to create the .swiftlint.yml
      When the user opens Other
      Then the app doesn't offer to create the .swiftlint.yml

    # SwiftLint finds that file only for the files beside it and below, and the rest of the project goes without.
    Scenario: A folder's own file doesn't count
      Given the file Sources/.swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      When the user opens Project
      Then the app offers to create the .swiftlint.yml

    Scenario: The file it creates is one SwiftLint can use
      Given SwiftLint 0.65.1 is installed
      When the user opens Project
      And the user creates the default .swiftlint.yml
      Then the app doesn't offer to create the .swiftlint.yml
      And the app finds nothing to repair
      And Version Check finds no issues
      And these rules run or not:
        | rule                | kind     | runs |
        | force_cast          | standard | yes  |
        | todo                | standard | no   |
        | trailing_whitespace | standard | no   |
        | empty_count         | opt-in   | yes  |
        | force_unwrapping    | opt-in   | yes  |
        | closure_spacing     | opt-in   | no   |

  Rule: Opening another project asks about the changes that aren't saved in this one

    Background:
      Given the .swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file ../Other/.swiftlint.yml:
        """yaml
        disabled_rules: [line_length]
        """
      And the user opens Project

    Scenario: Once the change is saved, it asks nothing
      When the user turns off the standard rule force_cast, without saving
      And the user saves the change to force_cast
      And the user opens Other
      Then the app has Other open
      And the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - todo
          - force_cast
        """

    Scenario: Save writes the change to the project it was made in, then opens the other
      When the user turns off the standard rule force_cast, without saving
      And the user opens Other, and answers "Save"
      Then the app asked about these changes to Project:
        | change     |
        | force_cast |
      And the app has Other open
      And the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - todo
          - force_cast
        """
      And the file ../Other/.swiftlint.yml is still:
        """yaml
        disabled_rules: [line_length]
        """
      When the user opens Project
      Then the app has Project open

    Scenario: Don't Save lets the change go, and opens the other
      When the user turns off the standard rule force_cast, without saving
      And the user opens Other, and answers "Don't Save"
      Then the app has Other open
      And the .swiftlint.yml is now:
        """yaml
        disabled_rules: [todo]
        """
      When the user opens Project
      And the user opens Other
      Then the app has Other open

    Scenario: Cancel keeps the project open and the change unsaved
      When the user turns off the standard rule force_cast, without saving
      And the user opens Other, and answers "Cancel"
      Then the app has Project open
      And the .swiftlint.yml is now:
        """yaml
        disabled_rules: [todo]
        """
      When the user opens Other, and answers "Save"
      Then the app asked about these changes to Project:
        | change     |
        | force_cast |
      And the app has Other open

    # Rule Detail shows one rule at a time. The change to a rule stays when the user goes on to another.
    Scenario: It asks about all the changes to rules at once, in the order they were made
      When the user turns off the standard rule force_cast, without saving
      And the user turns on the standard rule todo, without saving
      And the user turns on the opt-in rule empty_count, without saving
      And the user opens Other, and answers "Save"
      Then the app asked about these changes to Project:
        | change      |
        | force_cast  |
        | todo        |
        | empty_count |
      And the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """

    Scenario: Opening the project that is open already asks nothing, and keeps the change
      When the user turns off the standard rule force_cast, without saving
      And the user opens Project
      And the user opens Other, and answers "Cancel"
      Then the app asked about these changes to Project:
        | change     |
        | force_cast |

    Scenario: A folder the app can't open costs nobody their changes
      Given the folder Notes has only the file todo.txt
      When the user turns off the standard rule force_cast, without saving
      And the user opens Notes
      Then the app can't open Notes: 'The selected folder "Notes" does not appear to be a valid Swift project workspace.'
      When the user opens Other, and answers "Cancel"
      Then the app asked about these changes to Project:
        | change     |
        | force_cast |

  Rule: Save writes the changes to rules that it can, whatever the order they were made in

    A change being previewed is saved before them. If it can't be, none of them is either.

    # only_rules can't be left empty, so force_cast can go only once todo is there.
    Scenario: A change that needs another one is saved after it
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        """
      And the user opens Project
      When the user turns off the standard rule force_cast, without saving
      And the user turns on the standard rule todo, without saving
      And the user opens Other, and answers "Save"
      Then the app has Other open
      And the .swiftlint.yml is now:
        """yaml
        only_rules:
          - todo
        """

    # SwiftLint ignores this file until its lists are repaired. Turning on closure_spacing leaves them clashing, so the
    # app couldn't save that first. The question names the changes in the order they will be saved.
    Scenario: A repair is saved before the changes to rules
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        opt_in_rules: [empty_count]
        """
      And the user opens Project
      When the user turns on the opt-in rule closure_spacing, without saving
      And the user previews the repair, without saving
      And the user opens Other, and answers "Save"
      Then the app asked about these changes to Project:
        | change                       |
        | the repair of the rule lists |
        | closure_spacing              |
      And the app has Other open
      And the app finds nothing to repair
      And these rules run or not:
        | rule            | kind     | runs |
        | force_cast      | standard | yes  |
        | closure_spacing | opt-in   | yes  |

    Scenario: A change that can't be saved keeps the project open
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        """
      And the user opens Project
      When the user turns off the standard rule force_cast, without saving
      And the user opens Other, and answers "Save"
      Then the app refuses, since only_rules would be empty
      And the app has Project open
      And the .swiftlint.yml is now:
        """yaml
        only_rules: [force_cast]
        """
      When the user opens Other, and answers "Don't Save"
      Then the app has Other open

    Scenario: The others are saved, and only the one that can't be stays unsaved
      Given the .swiftlint.yml:
        """yaml
        child_config: team.yml
        """
      And the file team.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the user opens Project
      When the user turns on the standard rule todo, without saving
      And the user turns off the standard rule force_cast, without saving
      And the user opens Other, and answers "Save"
      Then the app refuses, since team.yml decides
      And the app has Project open
      And the .swiftlint.yml is now:
        """yaml
        child_config: team.yml
        disabled_rules:
          - force_cast
        """
      When the user opens Other, and answers "Cancel"
      Then the app asked about these changes to Project:
        | change |
        | todo   |

  Rule: Quitting asks the same

    Background:
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        """
      And the user opens Project

    Scenario Outline: <answer>, and the app quits
      When the user turns on the standard rule todo, without saving
      And the user quits the app, and answers "<answer>"
      Then the app asked about these changes to Project:
        | change |
        | todo   |
      When the user starts the app again
      Then these rules run or not:
        | rule       | kind     | runs   |
        | force_cast | standard | yes    |
        | todo       | standard | <todo> |

      Examples:
        | answer     | todo |
        | Save       | yes  |
        | Don't Save | no   |

    Scenario: Cancel keeps the app running and the change unsaved
      When the user turns on the standard rule todo, without saving
      And the user quits the app, and answers "Cancel"
      Then the app has Project open
      When the user quits the app, and answers "Cancel"
      Then the app asked about these changes to Project:
        | change |
        | todo   |

    Scenario: A change that can't be saved keeps the app running
      When the user turns off the standard rule force_cast, without saving
      And the user quits the app, and answers "Save"
      Then the app refuses, since only_rules would be empty
      And the app has Project open
