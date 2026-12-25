Feature: Turning a rule on or off
  A rule can be turned on or off in the Rule Browser and Rule Detail, and on in Rule Audit. All three change the rule
  lists in the same way: which list depends on the rule's kind, and on whether the file uses only_rules.

  "The user turns on" a rule stands for reviewing the change and saving it, and the file that follows is the whole file
  as saved. Rule Detail can also save the severity and options its form shows. Only the rule lists are shown here.

  Rule: Without only_rules, the rule's kind decides which list changes

    Scenario: A standard rule is off when disabled_rules lists it
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      When the user turns off the standard rule force_cast
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - todo
          - force_cast
        """
      When the user turns on the standard rule todo
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - force_cast
        """
      And these rules run or not:
        | rule       | kind     | runs |
        | force_cast | standard | no   |
        | todo       | standard | yes  |

    Scenario Outline: An <kind> rule is on when <list> lists it
      Given the .swiftlint.yml:
        """yaml
        <list>:
          - <listed>
        """
      When the user turns on the <kind> rule <other>
      Then the .swiftlint.yml is now:
        """yaml
        <list>:
          - <listed>
          - <other>
        """
      When the user turns off the <kind> rule <listed>
      Then the .swiftlint.yml is now:
        """yaml
        <list>:
          - <other>
        """
      And these rules run or not:
        | rule     | kind   | runs |
        | <listed> | <kind> | no   |
        | <other>  | <kind> | yes  |

      Examples:
        | kind     | list           | listed        | other         |
        | opt-in   | opt_in_rules   | explicit_init | empty_count   |
        | analyzer | analyzer_rules | explicit_self | unused_import |

    Scenario: A list comes with its first rule and goes with its last
      Given the .swiftlint.yml:
        """yaml
        included:
          - Sources
        """
      When the user turns on the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        included:
          - Sources
        opt_in_rules:
          - empty_count
        """
      When the user turns off the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        included:
          - Sources
        """

    # disabled_rules turns a rule off whatever else lists it, so adding the rule to opt_in_rules wouldn't be enough.
    Scenario: An opt-in rule that is turned on leaves disabled_rules too
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - empty_count
          - explicit_init
        opt_in_rules:
          - empty_count
        """
      When the user turns on the opt-in rule empty_count
      And the user turns on the opt-in rule explicit_init
      Then the .swiftlint.yml is now:
        """yaml
        opt_in_rules:
          - empty_count
          - explicit_init
        """
      And these rules run or not:
        | rule          | kind   | runs |
        | empty_count   | opt-in | yes  |
        | explicit_init | opt-in | yes  |

    Scenario: An opt-in rule that "all" turns on goes into disabled_rules
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules: [all]
        """
      When the user turns off the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        opt_in_rules: [all]
        disabled_rules:
          - empty_count
        """
      And these rules run or not:
        | rule          | kind   | runs |
        | empty_count   | opt-in | no   |
        | explicit_init | opt-in | yes  |

  Rule: A change overrides the parent_config, and leaves that file alone

    Scenario: A standard rule the parent turns off goes into opt_in_rules, which SwiftLint takes it from
      Given the file team.yml:
        """yaml
        disabled_rules: [identifier_name]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      When the user turns on the standard rule identifier_name
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        opt_in_rules:
          - identifier_name
        """
      And these rules run or not:
        | rule            | kind     | runs |
        | identifier_name | standard | yes  |
      When the user turns off the standard rule identifier_name
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        """

    Scenario: A standard rule the parent's only_rules leaves out does too
      Given the file team.yml:
        """yaml
        only_rules: [force_cast]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      When the user turns on the standard rule todo
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        opt_in_rules:
          - todo
        """

    # An older version of the app wrote such a block. SwiftLint doesn't know it.
    Scenario: A rules block in the parent doesn't count
      Given the file team.yml:
        """yaml
        rules:
          todo: false
        only_rules: [force_cast]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      When the user turns on the standard rule todo
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        opt_in_rules:
          - todo
        """
      And these rules run or not:
        | rule | kind     | runs |
        | todo | standard | yes  |

    Scenario Outline: An <kind> rule the parent turns on goes into disabled_rules
      Given the file team.yml:
        """yaml
        <list>: [<rule>]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      When the user turns off the <kind> rule <rule>
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        disabled_rules:
          - <rule>
        """
      When the user turns on the <kind> rule <rule>
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        """

      Examples:
        | kind     | list           | rule          |
        | opt-in   | opt_in_rules   | empty_count   |
        | analyzer | analyzer_rules | unused_import |

  Rule: Beneath an only_rules, custom_rules takes the names of the custom rules with it

    SwiftLint goes by each custom rule's own name there, so custom_rules alone wouldn't start or stop them (issue 221).

    Scenario: Custom rules a parent_config's only_rules turns on are turned off by name
      Given the file team.yml:
        """yaml
        only_rules: [force_cast, custom_rules]
        custom_rules:
          no_print:
            regex: 'print\('
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      When the user turns off the standard rule custom_rules
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        disabled_rules:
          - custom_rules
          - no_print
        """
      And these rules run or not:
        | rule         | kind     | runs |
        | custom_rules | standard | no   |
      When the user turns on the standard rule custom_rules
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        """

    Scenario: Custom rules a parent_config's only_rules leaves out are turned on by name
      Given the file team.yml:
        """yaml
        only_rules: [force_cast]
        custom_rules:
          no_print:
            regex: 'print\('
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      When the user turns on the standard rule custom_rules
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        opt_in_rules:
          - custom_rules
          - no_print
        """
      And these rules run or not:
        | rule         | kind     | runs |
        | custom_rules | standard | yes  |
      When the user turns off the standard rule custom_rules
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        """

    Scenario: A custom rule the file turns off itself stays off
      Given the file team.yml:
        """yaml
        only_rules: [force_cast]
        custom_rules:
          no_print:
            regex: 'print\('
          no_dump:
            regex: 'dump\('
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        disabled_rules:
          - no_dump
        """
      When the user turns on the standard rule custom_rules
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        disabled_rules:
          - no_dump
        opt_in_rules:
          - custom_rules
          - no_print
        """

    # Turning custom_rules off lists the names after it, so a name before it is the user's own.
    Scenario Outline: Turned off and on again, the custom rules that ran before run again, and no others
      Given the file team.yml:
        """yaml
        only_rules: [force_cast, <parent>]
        custom_rules:
          no_print:
            regex: 'print\('
          no_dump:
            regex: 'dump\('
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        disabled_rules:
          - <own>
        """
      When the user turns off the standard rule custom_rules
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        disabled_rules:
          - <own>
          - custom_rules
          - no_print
        """
      When the user turns on the standard rule custom_rules
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        disabled_rules:
          - <own>
        """

      Examples:
        | parent       | own     |
        | custom_rules | no_dump |
        | no_print     | todo    |

    Scenario: In the file's own only_rules, custom_rules covers its own custom rules but not the parent_config's
      Given the file team.yml:
        """yaml
        custom_rules:
          no_print:
            regex: 'print\('
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        only_rules:
          - force_cast
        custom_rules:
          no_dump:
            regex: 'dump\('
        """
      When the user turns on the standard rule custom_rules
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        only_rules:
          - force_cast
          - custom_rules
          - no_print
        custom_rules:
          no_dump:
            regex: 'dump\('
        """
      When the user turns off the standard rule custom_rules
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        only_rules:
          - force_cast
        custom_rules:
          no_dump:
            regex: 'dump\('
        """

    Scenario: A custom rule the child_config turns on can't be turned off
      Given the file strict.yml:
        """yaml
        opt_in_rules: [no_print]
        """
      And the .swiftlint.yml:
        """yaml
        child_config: strict.yml
        only_rules: [force_cast, custom_rules]
        custom_rules:
          no_print:
            regex: 'print\('
        """
      When the user turns off the standard rule custom_rules
      Then the app refuses, since strict.yml decides

  Rule: What a child_config decides can't be changed in the .swiftlint.yml

    SwiftLint reads a child_config last, so the app refuses the change and names that file.

    Scenario: A rule the child_config turns off can't be turned on
      Given the file strict.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the .swiftlint.yml:
        """yaml
        child_config: strict.yml
        """
      When the user turns on the standard rule todo
      Then the app refuses, since strict.yml decides

    Scenario: A rule the child_config turns on can't be turned off
      Given the file strict.yml:
        """yaml
        opt_in_rules: [empty_count]
        """
      And the .swiftlint.yml:
        """yaml
        child_config: strict.yml
        """
      When the user turns off the opt-in rule empty_count
      Then the app refuses, since strict.yml decides

  Rule: With only_rules, a rule joins or leaves that list, and never opt_in_rules or disabled_rules

    SwiftLint ignores a file that has only_rules beside either of those lists (issue 83).

    Scenario Outline: A rule that is turned on joins only_rules, even if it is <kind>
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        """
      When the user turns on the <kind> rule <rule>
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - <rule>
        """
      And the app finds nothing to repair
      And these rules run or not:
        | rule   | kind   | runs |
        | <rule> | <kind> | yes  |

      Examples:
        | kind     | rule        |
        | standard | line_length |
        | opt-in   | empty_count |

    Scenario: An analyzer rule that is turned on joins analyzer_rules, which SwiftLint runs beside only_rules
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        """
      When the user turns on the analyzer rule unused_import
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        analyzer_rules:
          - unused_import
        """
      And the app finds nothing to repair
      And these rules run or not:
        | rule          | kind     | runs |
        | unused_import | analyzer | yes  |

    Scenario: A rule that is turned off leaves whichever list has it
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
          - line_length
          - explicit_self
        analyzer_rules:
          - unused_import
        """
      When the user turns off the standard rule line_length
      And the user turns off the analyzer rule explicit_self
      And the user turns off the analyzer rule unused_import
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        """
      And these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | yes  |
        | line_length   | standard | no   |
        | explicit_self | analyzer | no   |
        | unused_import | analyzer | no   |

    Scenario: An empty only_rules is no list at all
      Given the .swiftlint.yml:
        """yaml
        only_rules: []
        """
      When the user turns on the opt-in rule empty_count
      And the user turns off the standard rule force_cast
      Then the .swiftlint.yml is now:
        """yaml
        only_rules: []
        opt_in_rules:
          - empty_count
        disabled_rules:
          - force_cast
        """

  Rule: The last rule in only_rules can't be turned off

    Since an empty only_rules is no list at all, that would turn on every rule SwiftLint runs by default. The app says
    so, and to turn on another rule first.

    Scenario: Turning off the last rule is refused, even with a rule in analyzer_rules
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        analyzer_rules:
          - unused_import
        """
      When the user turns off the standard rule force_cast
      Then the app refuses, since only_rules would be empty
      And the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        analyzer_rules:
          - unused_import
        """

    Scenario: Rules turned off together are refused together
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
          - empty_count
        """
      When the user turns off these rules together:
        | rule        | kind     |
        | force_cast  | standard |
        | empty_count | opt-in   |
      Then the app refuses, since only_rules would be empty
      And the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - empty_count
        """

    Scenario: Once another rule is on, the rule can be turned off
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        """
      When the user turns on the opt-in rule empty_count
      And the user turns off the standard rule force_cast
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - empty_count
        """

  Rule: A file SwiftLint ignores has to be repaired first, unless the change itself settles the clash

    Scenario: A change that leaves only_rules beside opt_in_rules is refused
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      When the user turns on the standard rule line_length
      Then the app refuses, since SwiftLint ignores the file
      And the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      When the app repairs the file
      And the user turns on the standard rule line_length
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - empty_count
          - line_length
        """

    Scenario: Turning on the only disabled rule settles the clash
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        disabled_rules:
          - empty_count
        """
      When the user turns on the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - empty_count
        """
      And the app finds nothing to repair

    Scenario: Turning off the only rule in opt_in_rules settles the clash
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      When the user turns off the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        """
      And the app finds nothing to repair

    # The repair adds empty_count to only_rules, so turning force_cast off doesn't empty the list then.
    Scenario: The last rule in only_rules can be turned off after the repair
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      When the user turns off the standard rule force_cast
      Then the app refuses, since SwiftLint ignores the file
      When the app repairs the file
      And the user turns off the standard rule force_cast
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - empty_count
        """

  Rule: A deprecated name is the rule's current name

    variable_name is now identifier_name, and if_let_shadowing is now shorthand_optional_binding.

    Scenario: A rule leaves a list that has its old name
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - variable_name
          - todo
        opt_in_rules:
          - if_let_shadowing
          - empty_count
        """
      When the user turns on the standard rule identifier_name
      And the user turns off the opt-in rule shorthand_optional_binding
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - todo
        opt_in_rules:
          - empty_count
        """

    Scenario: The last rule in only_rules is found by its old name
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - variable_name
        """
      When the user turns off the standard rule identifier_name
      Then the app refuses, since only_rules would be empty

    Scenario: enabled_rules, the old name of opt_in_rules, gets its new name
      Given the .swiftlint.yml:
        """yaml
        enabled_rules:
          - explicit_init
        """
      When the user turns on the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        opt_in_rules:
          - explicit_init
          - empty_count
        """

  Rule: A rule that is turned off loses its settings

    SwiftLint warns on every run about settings for a rule that is off, so they go with it. Turning the rule back on
    doesn't bring them back.

    Scenario: The settings are gone when the rule is turned back on
      Given the .swiftlint.yml:
        """yaml
        included:
          - Sources
        line_length: 140
        """
      When the user turns off the standard rule line_length
      Then the .swiftlint.yml is now:
        """yaml
        included:
          - Sources
        disabled_rules:
          - line_length
        """
      When the user turns on the standard rule line_length
      Then the .swiftlint.yml is now:
        """yaml
        included:
          - Sources
        """

    Scenario Outline: The settings go however they are written, such as <settings>
      Given the .swiftlint.yml:
        """yaml
        included:
          - Sources
        <settings>
        """
      When the user turns off the standard rule <rule>
      Then the .swiftlint.yml is now:
        """yaml
        included:
          - Sources
        disabled_rules:
          - <rule>
        """

      Examples: A severity on its own
        | rule       | settings          |
        | force_cast | force_cast: error |

      Examples: Under the rule's old name
        | rule                             | settings                                 |
        | implicit_optional_initialization | redundant_optional_initialization: error |
        | identifier_name                  | variable_name: {min_length: 2}           |

    # SwiftLint ignores a file that has settings under both of a rule's names, so the app never adds the other one.
    Scenario: A rule that is turned on keeps settings it already has, under the name they have
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - line_length
          - identifier_name
        line_length: 140
        variable_name:
          min_length: 2
        """
      When the user turns on the standard rule line_length
      And the user turns on the standard rule identifier_name
      Then the .swiftlint.yml is now:
        """yaml
        line_length: 140
        variable_name:
          min_length: 2
        """

  Rule: The rest of the file stays as it was

    Scenario: A rule's own comments leave with it
      Given the .swiftlint.yml:
        """yaml
        # Agreed with the team
        opt_in_rules: # ours
          - explicit_init # clearer
          # Slow on big files
          - empty_count # for now
          - first_where

        # Not our code
        excluded:
          - Pods
        """
      When the user turns off the opt-in rule empty_count
      And the user turns on the opt-in rule sorted_first_last
      Then the .swiftlint.yml is now:
        """yaml
        # Agreed with the team
        opt_in_rules: # ours
          - explicit_init # clearer
          - first_where
          - sorted_first_last

        # Not our code
        excluded:
          - Pods
        """

    Scenario: The other comments stay, also below the last rule
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo # why
          # Noisy
          - line_length
          # - nesting
        reporter: json
        """
      When the user turns off the standard rule force_cast
      Then the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - todo # why
          # Noisy
          - line_length
          - force_cast
          # - nesting
        reporter: json
        """

    Scenario: A list written on one line is written one rule to a line once it changes
      Given the .swiftlint.yml:
        """yaml
        excluded: [Pods]
        opt_in_rules: [explicit_init]
        """
      When the user turns on the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        excluded: [Pods]
        opt_in_rules:
          - explicit_init
          - empty_count
        """

  Rule: A file with nothing in it can be changed like any other

    # SwiftLint runs its standard rules, as it does with no file.
    Scenario: Its comments stay, set apart from the first list
      Given the .swiftlint.yml:
        """yaml
        # Agreed with the team
        # Nothing to change yet
        """
      Then these rules run or not:
        | rule        | kind     | runs |
        | todo        | standard | yes  |
        | empty_count | opt-in   | no   |
      When the user turns on the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        # Agreed with the team
        # Nothing to change yet

        opt_in_rules:
          - empty_count
        """
      When the user turns off the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        # Agreed with the team
        # Nothing to change yet
        """

    Scenario: The line that starts a YAML document stays first
      Given the .swiftlint.yml:
        """yaml
        ---
        """
      When the user turns off the standard rule todo
      Then the .swiftlint.yml is now:
        """yaml
        ---
        disabled_rules:
          - todo
        """

    # SwiftLint reads {} as a file with no settings.
    Scenario: A file with no comments of its own to keep is left with {}
      Given the .swiftlint.yml:
        """yaml
        # Noisy
        disabled_rules:
          - todo
        """
      When the user turns on the standard rule todo
      Then the .swiftlint.yml is now:
        """yaml
        {}
        """
