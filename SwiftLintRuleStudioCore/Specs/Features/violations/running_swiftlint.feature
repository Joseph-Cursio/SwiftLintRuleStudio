Feature: When the app runs SwiftLint without being asked
  The Dashboard, Rule Detail and Export Report count the violations of the last analysis. A count from before a change
  can be wrong: a rule that was just turned on would have 0 violations, as if the code were clean. So the app runs
  SwiftLint when a project is opened, and again after each change it makes to the .swiftlint.yml. Violations has a
  Refresh button too, for changes to the code.

  Background:
    Given SwiftLint has these rules:
      | rule        | kind     |
      | force_cast  | standard |
      | empty_count | opt-in   |
    And the project's Swift files break these rules:
      | file            | breaks                               |
      | Sources/A.swift | force_cast, empty_count, empty_count |

  Rule: Opening a project is enough to have its counts

    Scenario: The counts of a project that was never analyzed
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
        """
      When the user opens the project, and the app runs SwiftLint
      Then the Dashboard shows 0 for Errors and 3 for Warnings
      And Rule Detail shows "1" for the violations of force_cast
      And Rule Detail shows "2" for the violations of empty_count

  Rule: The counts follow each change the app makes to the .swiftlint.yml

    Scenario: A rule that is turned on has its violations counted
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      And the user opens the project, and the app runs SwiftLint
      Then Rule Detail shows "0" for the violations of empty_count
      When the user turns on the opt-in rule empty_count
      Then Rule Detail shows "2" for the violations of empty_count
      And the Dashboard shows 0 for Errors and 3 for Warnings

    Scenario: A rule that is turned off has none left, until the version before is restored
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
        """
      And the user opens the project, and the app runs SwiftLint
      When the user turns off the standard rule force_cast
      Then Rule Detail shows "0" for the violations of force_cast
      When the user restores the backup from 09:00:00
      Then Rule Detail shows "1" for the violations of force_cast

    Scenario: An import counts as a change
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - force_cast
        """
      And a config to import:
        """yaml
        opt_in_rules:
          - empty_count
        """
      And the user opens the project, and the app runs SwiftLint
      Then the Dashboard shows 0 for Errors and 0 for Warnings
      When the user imports it with Merge
      Then the Dashboard shows 0 for Errors and 2 for Warnings

    # Here a folder's own config has both lists, which SwiftLint stops at.
    Scenario: When SwiftLint fails, the counts stay, and the app says that they are from before
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      And the user opens the project, and the app runs SwiftLint
      Then Rule Detail shows "0" for the violations of empty_count
      Given the file Sources/.swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        disabled_rules:
          - empty_count
        """
      When the user turns on the opt-in rule empty_count
      Then the app says that the counts are from before, as the last analysis failed
      And Rule Detail shows "0" for the violations of empty_count
