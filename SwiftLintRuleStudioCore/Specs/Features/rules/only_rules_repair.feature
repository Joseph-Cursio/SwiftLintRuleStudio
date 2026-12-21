Feature: Repairing a .swiftlint.yml whose only_rules clashes with another list
  SwiftLint doesn't allow only_rules beside opt_in_rules or disabled_rules. It ignores a file that has both, every
  setting in it included, and lints with its defaults. (Given the file with --config, it stops with an error instead.)
  The app warns above every section, and Review Fix… shows the repair before it is saved. Older versions of the app
  wrote such files themselves (issue 83).

  The repair is meant to run what the file was asking for. "The app repairs the file" stands for reviewing the fix and
  saving it, and the file that follows is the whole file as saved.

  Rule: The app warns about only_rules beside opt_in_rules or disabled_rules

    Scenario Outline: A rule in <list> is enough for SwiftLint to ignore the file
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        <list>: [empty_count]
        """
      Then the app warns that SwiftLint ignores the file

      Examples:
        | list           |
        | opt_in_rules   |
        | disabled_rules |

      Examples: The old name of opt_in_rules
        | list          |
        | enabled_rules |

    Scenario: Lists that are empty or commented out don't clash
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        opt_in_rules: []
        disabled_rules:
          # - line_length
        """
      Then the app finds nothing to repair

    Scenario: An empty only_rules clashes with nothing
      Given the .swiftlint.yml:
        """yaml
        only_rules: []
        opt_in_rules: [empty_count]
        disabled_rules: [line_length]
        """
      Then the app finds nothing to repair

    Scenario: analyzer_rules may stand beside only_rules
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        analyzer_rules: [unused_import]
        """
      Then the app finds nothing to repair

  Rule: The repair moves the other lists into only_rules

    Scenario: Opt-in rules join only_rules, and disabled rules leave it
      Given the .swiftlint.yml:
        """yaml
        included:
          - Sources

        # Agreed with the team
        force_cast: error

        only_rules:
          - force_cast
          - line_length
        opt_in_rules:
          - empty_count
        disabled_rules:
          - line_length
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        included:
          - Sources

        # Agreed with the team
        force_cast: error

        only_rules:
          - force_cast
          - empty_count
        """
      And the app finds nothing to repair
      And these rules run or not:
        | rule        | kind     | runs |
        | force_cast  | standard | yes  |
        | line_length | standard | no   |
        | empty_count | opt-in   | yes  |

    Scenario: A rule listed as both on and off stays off
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
          - explicit_init
        disabled_rules:
          - empty_count
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - explicit_init
        """

    Scenario: A disabled analyzer rule leaves analyzer_rules
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        disabled_rules:
          - unused_import
        analyzer_rules:
          - unused_import
          - explicit_self
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        analyzer_rules:
          - explicit_self
        """

    Scenario: A deprecated name is the rule's current name
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - identifier_name
          - shorthand_optional_binding
        opt_in_rules:
          - if_let_shadowing
        disabled_rules:
          - variable_name
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - shorthand_optional_binding
        """

    Scenario: "all" is left out, since it names every opt-in rule only without only_rules
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - all
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        """

    Scenario: Comments above the lists that go move above only_rules
      Given the .swiftlint.yml:
        """yaml
        # The rules we agreed on
        only_rules:
          - force_cast
        # Worth trying
        opt_in_rules:
          - empty_count
        # Too noisy
        disabled_rules:
          - line_length
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        # The rules we agreed on
        # Worth trying
        # Too noisy
        only_rules:
          - force_cast
          - empty_count
        """

  Rule: The repair never empties only_rules

    An empty only_rules is no list at all, so emptying it would turn on every rule SwiftLint runs by default.

    Scenario: With every rule disabled, only_rules stays as it was
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        disabled_rules:
          - force_cast
          - empty_count
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        """

    Scenario: With every only_rules rule disabled, a disabled analyzer rule still leaves analyzer_rules
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        disabled_rules:
          - force_cast
          - unused_import
        analyzer_rules:
          - unused_import
          - explicit_self
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        analyzer_rules:
          - explicit_self
        """
      And these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | yes  |
        | unused_import | analyzer | no   |
        | explicit_self | analyzer | yes  |

  Rule: A rule belongs in only_rules or analyzer_rules, not both

    SwiftLint runs the rules of both lists, so a rule in both runs once. It warns on every run that the rule is listed
    twice. Taking one entry out changes nothing that runs.

    Scenario: The rule stays in analyzer_rules
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
          - unused_import
          - explicit_self
        analyzer_rules:
          - explicit_self
          - unused_import
        """
      Then the app warns that these rules are listed twice:
        | rule          |
        | unused_import |
        | explicit_self |
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        analyzer_rules:
          - explicit_self
          - unused_import
        """
      And the app finds nothing to repair

    Scenario: The rule stays in only_rules when nothing else is there
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - unused_import
        analyzer_rules:
          - unused_import
          - explicit_self
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - unused_import
        analyzer_rules:
          - explicit_self
        """

    Scenario: One repair settles a clash and a rule listed twice
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
          - unused_import
        opt_in_rules:
          - empty_count
        analyzer_rules:
          - unused_import
        """
      Then the app warns that SwiftLint ignores the file
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - empty_count
        analyzer_rules:
          - unused_import
        """
      And the app finds nothing to repair
