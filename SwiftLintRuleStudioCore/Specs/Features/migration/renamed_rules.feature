Feature: What the app does about rules SwiftLint has renamed, deprecated or removed

  SwiftLint renames, deprecates and removes rules from one version to the next. Version Check looks for such rules in the
  file, going by the SwiftLint installed. The Migration Assistant also asks for the version used before, and can change the
  file.

  Rule: A renamed rule is offered its new name once the SwiftLint installed has it

    Scenario: The version that brings the new name
      Given SwiftLint 0.17.0 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - variable_name
        """
      Then the Migration Assistant, from SwiftLint 0.16.1, plans:
        | tag  | step                                        |
        | Auto | Rename 'variable_name' to 'identifier_name' |

    # A release candidate comes before its release: 0.50.0-rc.1 is the one version that has if_let_shadowing as a rule.
    Scenario Outline: An earlier version, such as <installed>, only knows the old name
      Given SwiftLint <installed> is installed
      And the .swiftlint.yml:
        """yaml
        <list>:
          - <rule>
        """
      Then Version Check finds no issues
      And the Migration Assistant, from SwiftLint <previous>, plans nothing

      Examples:
        | installed   | previous | list           | rule             |
        | 0.16.1      | 0.15.0   | disabled_rules | variable_name    |
        | 0.50.0-rc.1 | 0.49.1   | opt_in_rules   | if_let_shadowing |

    Scenario: The rename is offered however long ago it was
      Given SwiftLint 0.65.0 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - variable_name
        """
      Then the Migration Assistant, from SwiftLint 0.64.1, plans:
        | tag  | step                                        |
        | Auto | Rename 'variable_name' to 'identifier_name' |

    # SwiftLint calls the old name deprecated, but it is one problem with one fix.
    Scenario: Version Check lists a renamed rule once
      Given SwiftLint 0.65.1 is installed
      And the .swiftlint.yml:
        """yaml
        operator_whitespace: error
        """
      Then Version Check reports:
        | section       | rule                | label                      |
        | Renamed Rules | operator_whitespace | → function_name_whitespace |

    # generic_type_name once did part of what identifier_name does, and multiple_closures_with_trailing_closure sounds like
    # trailing_closure, but SwiftLint still has all four.
    Scenario: A rule that only resembles another isn't renamed to it
      Given SwiftLint 0.65.0 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - generic_type_name
          - multiple_closures_with_trailing_closure
        """
      Then Version Check finds no issues
      And the Migration Assistant, from SwiftLint 0.64.1, plans nothing

  Rule: A rename changes the name everywhere in the file, and nothing SwiftLint checks

    Scenario: Lists, settings and a severity on its own
      Given SwiftLint has these rules:
        | rule                             | kind     |
        | force_cast                       | standard |
        | function_name_whitespace         | standard |
        | identifier_name                  | standard |
        | implicit_optional_initialization | standard |
        | redundant_self                   | opt-in   |
        | shorthand_optional_binding       | opt-in   |
      And SwiftLint 0.65.0 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - redundant_optional_initialization
          - force_cast

        opt_in_rules:
          - if_let_shadowing
          - redundant_self_in_closure

        # Short names are fine in closures.
        variable_name:
          min_length: 2

        operator_whitespace: error
        """
      When the user applies the migration from SwiftLint 0.64.1
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - implicit_optional_initialization
          - force_cast

        opt_in_rules:
          - shorthand_optional_binding
          - redundant_self

        # Short names are fine in closures.
        identifier_name:
          min_length: 2

        function_name_whitespace: error
        """
      And the change summary shows no change in what SwiftLint checks
      And Version Check finds no issues

    # Both have the same settings, but only one of them is the renamed rule.
    Scenario: The comments among a rule's settings go with it, and those of a removed rule go
      Given SwiftLint 0.65.1 is installed
      And the .swiftlint.yml:
        """yaml
        inert_defer:
          # The compiler does this now.
          severity: error
        # Short names are fine in closures.
        variable_name:
          # Agreed in May.
          severity: error
          # min_length: 2
        reporter: json
        """
      When the user applies the migration from SwiftLint 0.50.3
      Then the .swiftlint.yml is now:
        """yaml
        reporter: json
        # Short names are fine in closures.
        identifier_name:
          # Agreed in May.
          severity: error
          # min_length: 2
        """

    Scenario: Version Check fixes one rule at a time
      Given SwiftLint 0.65.1 is installed
      And the .swiftlint.yml:
        """yaml
        only_rules:
          - variable_name
          - redundant_self_in_closure
        """
      When the user fixes the renamed rule variable_name in Version Check
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - identifier_name
          - redundant_self_in_closure
        """

    Scenario: A list that has both names keeps the new one
      Given SwiftLint 0.65.0 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - variable_name
          - force_cast
          - identifier_name
        """
      When the user applies the migration from SwiftLint 0.64.1
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - force_cast
          - identifier_name
        """

    # SwiftLint ignores a file with settings under both names.
    Scenario: Settings under both names are put together, and the new name's count where they differ
      Given SwiftLint 0.65.0 is installed
      And the .swiftlint.yml:
        """yaml
        variable_name:
          min_length: 2
          max_length: 50
        identifier_name:
          max_length: 60
        """
      When the user applies the migration from SwiftLint 0.64.1
      Then the .swiftlint.yml is now:
        """yaml
        identifier_name:
          max_length: 60
          min_length: 2
        """

  Rule: A rule SwiftLint gives up is deprecated first, then removed

    Scenario Outline: inert_defer in SwiftLint <installed>
      Given SwiftLint <installed> is installed
      And the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - inert_defer
        """
      Then Version Check reports:
        | section   | rule        | label   |
        | <section> | inert_defer | <label> |

      Examples:
        | installed | section          | label             |
        | 0.51.0    | Deprecated Rules |                   |
        | 0.57.1    | Deprecated Rules |                   |
        | 0.58.0    | Removed Rules    | Removed in 0.58.0 |

    Scenario: A rule that isn't deprecated yet
      Given SwiftLint 0.50.3 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - inert_defer
        """
      Then Version Check finds no issues

    # 0.7.0 is an early version: its 7 comes before the 65 in 0.65.1.
    Scenario: A rule removed long ago
      Given SwiftLint 0.65.1 is installed
      And the .swiftlint.yml:
        """yaml
        variable_name_max_length: 50
        """
      Then Version Check reports:
        | section       | rule                     | label            |
        | Removed Rules | variable_name_max_length | Removed in 0.7.0 |

    # The rule still runs, so whether to drop it already is the user's choice.
    Scenario: The Migration Assistant names a rule that is only deprecated, and leaves it to the user
      Given SwiftLint 0.54.0 is installed
      And the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - inert_defer
        """
      Then the Migration Assistant, from SwiftLint 0.53.0, plans:
        | tag    | step                                                                                                                      |
        | Manual | Consider removing 'inert_defer': Deprecated in favor of the Swift compiler's warning for a defer at the end of its scope. |
      And Version Check reports:
        | section          | rule        | label |
        | Deprecated Rules | inert_defer |       |

  Rule: A migration to a version without the rule takes the rule out of the file

    Scenario: It leaves every list, and its settings and comments go with it
      Given SwiftLint 0.58.0 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - inert_defer # Too picky.
          # Our casts are all checked.
          - force_cast

        # The only opt-in rule we use.
        opt_in_rules:
          - anyobject_protocol

        unused_capture_list: error

        # Agreed by the team.
        anyobject_protocol:
          severity: error

        reporter: json
        """
      When the user applies the migration from SwiftLint 0.56.2
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          # Our casts are all checked.
          - force_cast

        reporter: json
        """
      And Version Check finds no issues

    Scenario: The plan says why, and which rule to use instead
      Given SwiftLint 0.34.0 is installed
      And the .swiftlint.yml:
        """yaml
        analyzer_rules:
          - unused_private_declaration

        reporter: json
        """
      Then the Migration Assistant, from SwiftLint 0.33.1, plans:
        | tag  | step                                                                                              |
        | Auto | Remove 'unused_private_declaration': Removed. Use the analyzer rule 'unused_declaration' instead. |
      When the user applies the migration from SwiftLint 0.33.1
      Then the .swiftlint.yml is now:
        """yaml
        reporter: json
        """

    Scenario: The rule is taken out however long ago it was removed
      Given SwiftLint 0.65.0 is installed
      And the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - inert_defer
        """
      Then the Migration Assistant, from SwiftLint 0.64.1, plans:
        | tag  | step                                                                                               |
        | Auto | Remove 'inert_defer': Removed after being deprecated. The Swift compiler warns about this instead. |
      And Version Check reports:
        | section       | rule        | label             |
        | Removed Rules | inert_defer | Removed in 0.58.0 |

    # SwiftLint lets a custom rule have the name, and disabled_rules then turns that rule off.
    Scenario: A custom rule with the name of a removed rule stays
      Given SwiftLint 0.65.1 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - valid_docs
        custom_rules:
          valid_docs:
            regex: "TODO"
        """
      Then Version Check finds no issues
      And the Migration Assistant, from SwiftLint 0.65.0, plans:
        | tag    | step                                                                      |
        | Manual | New rules available: legacy_swiftui_aspect_ratio. Consider enabling them. |

    # SwiftLint puts the file and its parent together, so disabled_rules turns the parent's rule off.
    Scenario: So does one from a config the file pulls in
      Given SwiftLint 0.65.1 is installed
      And the file ../Shared/base.yml:
        """yaml
        custom_rules:
          valid_docs:
            regex: "TODO"
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        disabled_rules:
          - valid_docs
          - inert_defer
        """
      When the user applies the migration from SwiftLint 0.65.0
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: ../Shared/base.yml
        disabled_rules:
          - valid_docs
        """
      And Version Check finds no issues

    Scenario: It leaves only_rules if another rule is left there
      Given SwiftLint 0.58.0 is installed
      And the .swiftlint.yml:
        """yaml
        only_rules:
          - inert_defer
          - force_cast
        """
      When the user applies the migration from SwiftLint 0.57.1
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        """

    # SwiftLint runs nothing for this file: it has only_rules, and no rule by that name. Without the list it would run
    # every standard rule.
    Scenario: The last rule in only_rules stays, and the plan asks the user for others
      Given SwiftLint 0.58.0 is installed
      And the .swiftlint.yml:
        """yaml
        unused_capture_list: error

        only_rules:
          - inert_defer
        """
      Then the Migration Assistant, from SwiftLint 0.57.1, plans:
        | tag    | step                                                                                                                                                                                    |
        | Auto   | Remove 'unused_capture_list': Removed after being deprecated. The Swift compiler warns about this instead.                                                                              |
        | Manual | only_rules lists only rules SwiftLint has removed: inert_defer. Add the rules you want to run, then detect migrations again. Emptying the list would turn on SwiftLint's default rules. |
        | Manual | New rules available: async_without_await, redundant_sendable. Consider enabling them.                                                                                                   |
      When the user applies the migration from SwiftLint 0.57.1
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - inert_defer
        """
      And these rules run or not:
        | rule       | kind     | runs |
        | force_cast | standard | no   |

  Rule: Rules that are new to the file are listed, and left to the user

    Scenario: The plan names the rules added since the previous version
      Given SwiftLint 0.57.0 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - force_cast
        """
      Then the Migration Assistant, from SwiftLint 0.56.2, plans:
        | tag    | step                                                                                                                        |
        | Manual | New rules available: attribute_name_spacing, optional_data_string_conversion, prefer_type_checking. Consider enabling them. |

    Scenario: A rule the file has already isn't new, even under its old name
      Given SwiftLint 0.60.0 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - redundant_optional_initialization
        """
      Then the Migration Assistant, from SwiftLint 0.59.1, plans:
        | tag    | step                                                                             |
        | Auto   | Rename 'redundant_optional_initialization' to 'implicit_optional_initialization' |
        | Manual | New rules available: prefer_condition_list. Consider enabling them.              |

    # opaque_over_existential was only in 0.59.0.
    Scenario: A rule that came and went since the previous version isn't new
      Given SwiftLint 0.59.1 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - force_cast
        """
      Then the Migration Assistant, from SwiftLint 0.58.2, plans nothing

    # The table has a rule the file doesn't name, one it does, one it has under its old name, one this version doesn't have
    # yet and one it no longer has.
    Scenario: Version Check offers every rule the SwiftLint installed has and the file doesn't
      Given SwiftLint 0.62.0 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - no_empty_block
          - operator_whitespace
        """
      Then Version Check offers these rules as new or not:
        | rule                     | offered |
        | prefer_asset_symbols     | yes     |
        | no_empty_block           | no      |
        | function_name_whitespace | no      |
        | redundant_self           | no      |
        | opaque_over_existential  | no      |

  Rule: A file SwiftLint ignores has to be repaired first

    Scenario: A rename beside a clash of rule lists
      Given SwiftLint 0.65.0 is installed
      And the .swiftlint.yml:
        """yaml
        only_rules:
          - variable_name
        disabled_rules:
          - force_cast
        """
      When the user applies the migration from SwiftLint 0.64.1
      Then the app refuses, since SwiftLint ignores the file
      When the user fixes the renamed rule variable_name in Version Check
      Then the app refuses, since SwiftLint ignores the file
