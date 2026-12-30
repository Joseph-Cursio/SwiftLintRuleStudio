Feature: Importing a .swiftlint.yml from a URL
  Import Config fetches a config from a URL and shows it, with any warnings, before anything changes. The user then
  chooses Merge, which brings its settings into the project's file, or Replace, which puts it in that file's place.

  "The user imports it" stands for fetching the config, choosing one of the two and clicking Apply Import, and the file
  that follows is the whole file as saved.

  Rule: Replace leaves the imported file, as it was written

    Scenario: The imported file's comments and layout stay, and the old file's go
      Given the .swiftlint.yml:
        """yaml
        # Our own rules
        disabled_rules:
          - todo # for now

        line_length: 140
        """
      And a config to import:
        """yaml
        # Shared by every team
        opt_in_rules: [empty_count, first_where] # agreed in May

        # Not our code
        excluded:
          # Made by a script
          - Generated

        line_length:
          error: 200
          warning: 120
        """
      When the user imports it with Replace
      Then the .swiftlint.yml is now:
        """yaml
        # Shared by every team
        opt_in_rules: [empty_count, first_where] # agreed in May

        # Not our code
        excluded:
          # Made by a script
          - Generated

        line_length:
          error: 200
          warning: 120
        """

    Scenario: Settings the app has no screen for come too
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      And a config to import:
        """yaml
        strict: true
        line_length: [120, 200]
        custom_rules:
          no_print:
            regex: 'print\('
        """
      When the user imports it with Replace
      Then the .swiftlint.yml is now:
        """yaml
        strict: true
        line_length: [120, 200]
        custom_rules:
          no_print:
            regex: 'print\('
        """

    # SwiftLint has no such setting: it warns that the setting is invalid, and runs the rule (issue 128, case 4). The
    # app reads it as turning the rule off, and never writes it.
    Scenario: A rule set to false is left out, and the preview says it changes nothing
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      And a config to import:
        """yaml
        reporter: json
        force_cast: false
        """
      Then the import preview warns:
        | warning                                                                                                                               |
        | SwiftLint can't read the settings of force_cast, so importing them changes nothing. To turn a rule off, list it under disabled_rules. |
      When the user imports it with Replace
      Then the .swiftlint.yml is now:
        """yaml
        reporter: json
        """

    # Should the app refuse? Nothing is left of the project's settings, and the warning doesn't say so.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/147
    @undecided
    Scenario: A file with nothing but comments takes the project's settings away
      Given the .swiftlint.yml:
        """yaml
        line_length: 140
        """
      And a config to import:
        """yaml
        # Nothing here yet
        """
      Then the import preview warns:
        | warning                                         |
        | Configuration appears empty - no rules defined. |
      When the user imports it with Replace
      Then the .swiftlint.yml is now:
        """yaml
        # Nothing here yet
        """

  Rule: Merge takes the import's settings over the file's own

    Scenario: A rule's settings are replaced whole, and the rest of the file stays
      Given the .swiftlint.yml:
        """yaml
        # Wide screens
        line_length:
          warning: 140
          error: 200

        type_body_length: 300 # for now
        reporter: xcode
        """
      And a config to import:
        """yaml
        # Their comments stay behind
        line_length: 120
        force_cast: error
        reporter: json
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        # Wide screens
        line_length:
          warning: 120

        type_body_length: 300 # for now
        reporter: json

        force_cast: error
        """

    # SwiftLint ignores a file that has settings under both of a rule's names. variable_name is now identifier_name.
    Scenario Outline: The settings go under the name the file already uses, <own>
      Given the .swiftlint.yml:
        """yaml
        <own>:
          min_length: 2
        """
      And a config to import:
        """yaml
        <imported>:
          min_length: 4
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        <own>:
          min_length: 4
        """

      Examples:
        | own             | imported        |
        | variable_name   | identifier_name |
        | identifier_name | variable_name   |

    Scenario: Settings in a form the app doesn't read arrive as they are written
      Given the .swiftlint.yml:
        """yaml
        line_length:
          warning: 140
        reporter: json
        """
      And a config to import:
        """yaml
        line_length: [120, 200]
        file_length: [400, 500]
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        line_length:
          - 120
          - 200
        reporter: json
        file_length:
          - 400
          - 500
        """

    # SwiftLint calls such a line invalid, and runs the rule with its defaults. Only disabled_rules turns a rule off.
    Scenario Outline: A line SwiftLint can't read changes nothing, and the preview says so, such as <line>
      Given the .swiftlint.yml:
        """yaml
        force_cast: warning # for now
        """
      And a config to import:
        """yaml
        <line>
        force_try: error
        """
      Then the import preview warns:
        | warning                                                                                                                               |
        | SwiftLint can't read the settings of force_cast, so importing them changes nothing. To turn a rule off, list it under disabled_rules. |
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        force_cast: warning # for now
        force_try: error
        """

      Examples:
        | line              |
        | force_cast: false |
        | force_cast: true  |
        | force_cast:       |

  Rule: Merge joins the lists, and sorts each list it joins

    Scenario: Rules and paths of both files
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
          - force_cast
        opt_in_rules:
          - first_where
        included:
          - Tests
          - Sources
        excluded:
          - Pods
        """
      And a config to import:
        """yaml
        disabled_rules: [line_length, todo]
        opt_in_rules: [empty_count]
        analyzer_rules: [unused_import]
        excluded: [Generated]
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - force_cast
          - line_length
          - todo
        opt_in_rules:
          - empty_count
          - first_where
        included:
          - Tests
          - Sources
        excluded:
          - Generated
          - Pods
        analyzer_rules:
          - unused_import
        """

    Scenario: A list that only grows at its end keeps its comments
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          # Slow on big files
          - empty_count # for now
        """
      And a config to import:
        """yaml
        opt_in_rules:
          - first_where
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        opt_in_rules:
          # Slow on big files
          - empty_count # for now
          - first_where
        """

    # Should new rules go at the end, unsorted, as they do when a rule is turned on? Then the comments would stay.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/147
    @undecided
    Scenario: A list whose order changes loses its comments
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          # Agreed with the team
          - first_where
        """
      And a config to import:
        """yaml
        opt_in_rules:
          - empty_count
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        opt_in_rules:
          - empty_count
          - first_where
        """

    # Should the import win, as its settings do? Import Config says "imported rules override conflicts", but a rule in
    # both lists is off. SwiftLint would run it if the import were a child config of the file.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/147
    @undecided
    Scenario: An opt-in rule the file disables stays off, though the import turns it on
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - empty_count
        """
      And a config to import:
        """yaml
        opt_in_rules:
          - empty_count
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - empty_count
        opt_in_rules:
          - empty_count
        """
      And these rules run or not:
        | rule        | kind   | runs |
        | empty_count | opt-in | no   |

  Rule: Merge never leaves only_rules beside opt_in_rules or disabled_rules

    SwiftLint ignores a file that has only_rules beside either of those lists (issue 83).

    Scenario: The import's only_rules takes the place of both lists
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        opt_in_rules:
          - empty_count
        line_length: 140
        """
      And a config to import:
        """yaml
        only_rules:
          - line_length
          - force_cast
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        line_length: 140
        only_rules:
          - force_cast
          - line_length
        """
      And the app finds nothing to repair

    Scenario: A rule the file disables is on when the import's only_rules has it
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - force_cast
        """
      And a config to import:
        """yaml
        only_rules:
          - force_cast
          - todo
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - todo
        """

    Scenario: The only_rules of both files are joined
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - todo
        """
      And a config to import:
        """yaml
        only_rules:
          - force_cast
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - todo
        """

    Scenario: An import without only_rules changes the one the file has
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - line_length
          - force_cast
        """
      And a config to import:
        """yaml
        disabled_rules:
          - line_length
        opt_in_rules:
          - empty_count
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - empty_count
        """
      And the app finds nothing to repair

    # SwiftLint would keep no_dump if the import were a child config of the file. The app reads the merged file as one,
    # where disabling custom_rules turns off every custom rule.
    Scenario: An import that disables custom_rules takes out those that only_rules lists by name
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
          - no_dump
        custom_rules:
          no_dump:
            regex: "dump"
        """
      And a config to import:
        """yaml
        disabled_rules:
          - custom_rules
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        custom_rules:
          no_dump:
            regex: "dump"
        """

    # An empty only_rules would turn on every rule SwiftLint runs by default.
    Scenario: Those listed by name stay when nothing else is left
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - no_dump
          - force_cast
        custom_rules:
          no_dump:
            regex: "dump"
        """
      And a config to import:
        """yaml
        disabled_rules:
          - custom_rules
          - force_cast
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - no_dump
        custom_rules:
          no_dump:
            regex: "dump"
        """

  Rule: Merge adds the import's custom rules to the file's own

    Scenario: A custom rule that both files have is replaced whole
      Given the .swiftlint.yml:
        """yaml
        custom_rules:
          no_print:
            regex: 'print\('
            severity: error
          no_sleep:
            regex: 'sleep\('
        reporter: json
        """
      And a config to import:
        """yaml
        custom_rules:
          no_print:
            regex: 'NSLog\('
          no_exit:
            regex: 'exit\('
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        custom_rules:
          no_print:
            regex: 'NSLog\('
          no_sleep:
            regex: 'sleep\('
          no_exit:
            regex: 'exit\('
        reporter: json
        """

    # SwiftLint runs a custom rule beside only_rules only if the list has the rule's name, or custom_rules.
    Scenario Outline: They run in a file with only_rules too, whether or not it has <listed>
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - <listed>
        """
      And a config to import:
        """yaml
        custom_rules:
          no_print:
            regex: 'print\('
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - <listed><added>
        custom_rules:
          no_print:
            regex: 'print\('
        """

      Examples:
        | listed       | added          |
        | force_cast   | \n  - no_print |
        | custom_rules |                |

  Rule: Merge takes SwiftLint's other options from the import, apart from those that name a file

    Scenario: The import's options win, and the file keeps those the import doesn't set
      Given the .swiftlint.yml:
        """yaml
        warning_threshold: 50 # for now
        cache_path: .cache
        """
      And a config to import:
        """yaml
        warning_threshold: 10
        force_try: error
        allow_zero_lintable_files: true
        parent_config: https://example.com/base.yml
        """
      Then the import preview calls it valid
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        warning_threshold: 10 # for now
        cache_path: .cache
        allow_zero_lintable_files: true
        force_try: error
        parent_config: https://example.com/base.yml
        """

    # SwiftLint crashes on a file that has both set to true.
    Scenario Outline: An import that is <imported> ends the file's <own>
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        <own>: true
        """
      And a config to import:
        """yaml
        <imported>: true
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        reporter: json
        <imported>: true
        """

      Examples:
        | own     | imported |
        | lenient | strict   |
        | strict  | lenient  |

    # The file that such an option names isn't imported with it.
    Scenario Outline: An option that names a file stays behind, and the preview says so, such as <option>
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      And a config to import:
        """yaml
        force_try: error
        <option>: <file>
        """
      Then the import preview warns:
        | warning                                                                                |
        | Merge leaves out <option>, because a file that an option names isn't imported with it. |
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - todo
        force_try: error
        """

      Examples:
        | option         | file              |
        | parent_config  | base.yml          |
        | child_config   | strict.yml        |
        | baseline       | baseline.json     |
        | write_baseline | out/baseline.json |

  Rule: The app refuses when SwiftLint ignores either file

    Scenario Outline: An import SwiftLint ignores can't be applied, even with <mode>
      Given the .swiftlint.yml:
        """yaml
        line_length: 140
        """
      And a config to import:
        """yaml
        only_rules: [force_cast]
        <list>: [empty_count]
        """
      When the user imports it with <mode>
      Then the app refuses, since SwiftLint ignores the file
      And the .swiftlint.yml is now:
        """yaml
        line_length: 140
        """

      Examples:
        | mode    | list           |
        | Merge   | opt_in_rules   |
        | Replace | disabled_rules |

    Scenario: The preview warns about such an import first
      Given a config to import:
        """yaml
        only_rules: [force_cast]
        opt_in_rules: [empty_count]
        """
      Then the import preview warns:
        | warning                                                                                                                                       |
        | SwiftLint rejects this configuration: it lists rules under only_rules and also under opt_in_rules or disabled_rules, so it can't be imported. |

    Scenario: A file SwiftLint ignores has to be repaired before a merge
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      And a config to import:
        """yaml
        only_rules:
          - todo
        """
      When the user imports it with Merge
      Then the app refuses, since SwiftLint ignores the file
      And the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """

    Scenario: Replace needs no repair, since nothing of the file is left
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      And a config to import:
        """yaml
        only_rules:
          - todo
        """
      When the user imports it with Replace
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - todo
        """

  Rule: The preview warns about an import with no rules in it

    Scenario Outline: A file with only <content> has no rules
      Given a config to import:
        """yaml
        <content>
        """
      Then the import preview warns:
        | warning                                         |
        | Configuration appears empty - no rules defined. |

      Examples:
        | content          |
        | # a comment      |
        | excluded: [Pods] |
        | reporter: json   |

    Scenario Outline: A rule anywhere is enough, such as <content>
      Given a config to import:
        """yaml
        <content>
        """
      Then the import preview calls it valid

      Examples:
        | content                                    |
        | analyzer_rules: [unused_import]            |
        | line_length: 120                           |
        | line_length: [120, 200]                    |
        | force_cast: error                          |
        | custom_rules: {no_print: {regex: "print"}} |

  Rule: The preview counts the changes that the chosen mode makes

    Scenario: Merge keeps what the import doesn't mention, and Replace doesn't
      Given SwiftLint has these rules:
        | rule        | kind     |
        | todo        | standard |
        | line_length | standard |
        | empty_count | opt-in   |
      And the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
        line_length: 140
        """
      And a config to import:
        """yaml
        disabled_rules:
          - todo
        """
      Then the import preview counts these changes for Merge:
        | change               |
        | 1 rule(s) turned off |
      And the import preview counts these changes for Replace:
        | change                          |
        | 2 rule(s) turned off            |
        | 1 rule(s) with changed settings |
      When the user imports it with Merge
      Then the change summary shows:
        | section          | rule | line |
        | Rules turned off | todo |      |

    Scenario: Merge has no count for a file that has to be repaired first
      Given SwiftLint has these rules:
        | rule        | kind     |
        | force_cast  | standard |
        | todo        | standard |
        | empty_count | opt-in   |
      And the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      And a config to import:
        """yaml
        only_rules:
          - todo
        """
      Then the import preview has no count for Merge
      And the import preview warns:
        | warning                                                                                                                                                            |
        | Merge can't be used until your .swiftlint.yml is repaired: it lists rules under only_rules and also under opt_in_rules or disabled_rules, which SwiftLint rejects. |
      # todo ran already, as SwiftLint ignores the file and runs its standard rules.
      And the import preview counts these changes for Replace:
        | change                     |
        | 1 rule(s) turned off       |
        | 1 other setting(s) changed |

    Scenario Outline: An import that can't be applied has no count for <mode>
      Given the .swiftlint.yml:
        """yaml
        line_length: 140
        """
      And a config to import:
        """yaml
        only_rules: [force_cast]
        opt_in_rules: [empty_count]
        """
      Then the import preview has no count for <mode>

      Examples:
        | mode    |
        | Merge   |
        | Replace |

  Rule: A project with no .swiftlint.yml gets the import as its file

    Scenario: Replace writes it as it was written
      Given the project has no .swiftlint.yml
      And a config to import:
        """yaml
        opt_in_rules: [empty_count] # agreed in May
        """
      When the user imports it with Replace
      Then the .swiftlint.yml is now:
        """yaml
        opt_in_rules: [empty_count] # agreed in May
        """

    Scenario: Merge has nothing to leave out
      Given the project has no .swiftlint.yml
      And a config to import:
        """yaml
        parent_config: base.yml
        force_try: error
        """
      Then the import preview calls it valid
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: base.yml
        force_try: error
        """

    # Should Merge do the same as Replace here? There is nothing to merge with, and some comments and the layout go.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/147
    @undecided
    Scenario: Merge writes it out again in full
      Given the project has no .swiftlint.yml
      And a config to import:
        """yaml
        # Shared by every team
        opt_in_rules: [empty_count] # agreed in May

        line_length: 120
        """
      When the user imports it with Merge
      Then the .swiftlint.yml is now:
        """yaml
        # Shared by every team
        opt_in_rules:
          - empty_count
        line_length: 120
        """
