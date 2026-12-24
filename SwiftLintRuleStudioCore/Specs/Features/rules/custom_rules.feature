Feature: The rules a project defines itself, under custom_rules
  custom_rules in a .swiftlint.yml gives the project rules of its own, each with a name and a regex to look for.
  SwiftLint runs them beside its own, and custom_rules in disabled_rules or only_rules stands for them all. The app's
  list of rules has only SwiftLint's, so custom rules show in the Config Map and in the change summary.

  What an only_rules does with custom rules is in nearest_config.feature, and turning custom_rules on and off in the app
  is in toggling_rules.feature.

  Background:
    Given SwiftLint has these rules:
      | rule             | kind     |
      | custom_rules     | standard |
      | force_cast       | standard |
      | identifier_name  | standard |
      | todo             | standard |
      | force_unwrapping | opt-in   |

  Rule: Every custom rule runs, unless it or custom_rules is disabled

    Scenario: One runs without being in a list
      Given the .swiftlint.yml:
        """yaml
        disabled_rules: [no_print]
        custom_rules:
          no_print:
            regex: 'print\('
        """
      When the .swiftlint.yml becomes:
        """yaml
        custom_rules:
          no_print:
            regex: 'print\('
        """
      Then the change summary shows:
        | section         | rule     | line |
        | Rules turned on | no_print |      |

    Scenario: disabled_rules turns one off by its name
      Given the .swiftlint.yml:
        """yaml
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules: [no_print]
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """
      Then the change summary shows:
        | section          | rule     | line |
        | Rules turned off | no_print |      |

    Scenario: custom_rules in disabled_rules turns them all off
      Given the .swiftlint.yml:
        """yaml
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules: [custom_rules]
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """
      Then the change summary shows:
        | section          | rule         | line |
        | Rules turned off | custom_rules |      |

    Scenario: A folder's file can turn one off there
      Given the file .swiftlint.yml:
        """yaml
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [no_print]
        """
      Then the Config Map shows these settings for root:
        | rule | state | detail | set by |
      And the Config Map shows these settings for Tests:
        | rule     | state          | detail | set by |
        | no_print | off (disabled) |        | Tests  |

  Rule: A custom rule with settings SwiftLint can't use doesn't run

    SwiftLint warns about the settings, and goes on as though the file didn't define the rule.

    Scenario Outline: <what> stops the rule, and leaves the other one running
      Given the .swiftlint.yml:
        """yaml
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """
      When the .swiftlint.yml becomes:
        """yaml
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            <settings>
        """
      Then the change summary shows:
        | section          | rule     | line                 |
        | Rules turned off | no_print |                      |
        | Other changes    |          | custom_rules changed |

      Examples:
        | what                       | settings                           |
        | Having no regex            | message: Use the logger            |
        | A regex that isn't one     | regex: 'print('                    |
        | A severity SwiftLint lacks | {regex: 'print\(', severity: high} |

  Rule: A custom rule can have the name of one of SwiftLint's rules, and the Config Map warns about it

    SwiftLint says nothing. It takes them for two rules, but reports both under the one name, and that name in
    disabled_rules turns off both.

    Scenario: Only the rule that shares its name is in the warning
      Given the file .swiftlint.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
          no_print:
            regex: 'print\('
        """
      Then the Config Map warns that these custom rules in root have a SwiftLint rule's name:
        | rule       |
        | force_cast |

    Scenario: The change summary has one row for the two when the name is disabled
      Given the .swiftlint.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules: [force_cast]
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      Then the change summary shows:
        | section          | rule       | line |
        | Rules turned off | force_cast |      |

    Scenario: The warning is with the folder whose file defines the rule
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        custom_rules:
          force_unwrapping:
            regex: 'url!'
        """
      Then the Config Map warns about no custom rule in root
      And the Config Map warns that these custom rules in Tests have a SwiftLint rule's name:
        | rule             |
        | force_unwrapping |

    Scenario Outline: A rule that the file's <link> defines is in the warning too
      Given the file .swiftlint.yml:
        """yaml
        <link>: team.yml
        """
      And the file team.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      Then the Config Map warns that these custom rules in root have a SwiftLint rule's name:
        | rule       |
        | force_cast |

      Examples:
        | link          |
        | parent_config |
        | child_config  |

    Scenario: A rule with settings SwiftLint can't use shares nothing, since it doesn't run
      Given the file .swiftlint.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
            severity: high
        """
      Then the Config Map warns about no custom rule in root

  Rule: The app warns about such a name in every section, until the user dismisses the warning

    The name is most likely an accident, and the Config Map is no place to look for one. This warning is about the open
    project's own .swiftlint.yml and the configs it pulls in. One in another folder has only the Config Map's.

    Scenario: The open project's file defines the rule
      Given these Swift projects:
        | folder  |
        | Project |
      And the file .swiftlint.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      When the user opens Project
      Then the app warns that these custom rules have a SwiftLint rule's name:
        | rule       |
        | force_cast |

    Scenario: A config the file pulls in defines the rule
      Given these Swift projects:
        | folder  |
        | Project |
      And the file .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      And the file team.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      When the user opens Project
      Then the app warns that these custom rules have a SwiftLint rule's name:
        | rule       |
        | force_cast |

    Scenario: A config in another folder of the project defines the rule
      Given these Swift projects:
        | folder  |
        | Project |
      And the file .swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      When the user opens Project
      Then the app warns about no custom rule

    Scenario: SwiftLint rejects the file, and the custom rules with it
      Given these Swift projects:
        | folder  |
        | Project |
      And the file .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        disabled_rules: [todo]
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      When the user opens Project
      Then the app warns about no custom rule

    Scenario: SwiftLint ignores the file for one it pulls in, and the custom rules with it
      Given these Swift projects:
        | folder  |
        | Project |
      And the file base.yml:
        """yaml
        disabled_rules: [x
        """
      And the file .swiftlint.yml:
        """yaml
        parent_config: base.yml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      When the user opens Project
      Then the app warns about no custom rule

    Scenario: Once dismissed, it doesn't come back for the same name
      Given these Swift projects:
        | folder  |
        | Project |
      And the file .swiftlint.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      When the user opens Project
      And the user dismisses the warning about custom rules
      Then the app warns about no custom rule
      When the user quits the app
      And the user starts the app again
      And the user opens Project
      Then the app warns about no custom rule
      But the Config Map warns that these custom rules in root have a SwiftLint rule's name:
        | rule       |
        | force_cast |

    Scenario: It comes back for another name
      Given these Swift projects:
        | folder  |
        | Project |
      And the .swiftlint.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      When the user opens Project
      And the user dismisses the warning about custom rules
      And the .swiftlint.yml becomes:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
          todo:
            regex: 'later'
        """
      Then the app warns that these custom rules have a SwiftLint rule's name:
        | rule |
        | todo |

    Scenario: Another project with the same name in it has a warning of its own
      Given these Swift projects:
        | folder  |
        | Project |
        | Other   |
      And the file .swiftlint.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      And the file ../Other/.swiftlint.yml:
        """yaml
        custom_rules:
          force_cast:
            regex: 'as!'
        """
      When the user opens Project
      And the user dismisses the warning about custom rules
      And the user opens Other
      Then the app warns that these custom rules have a SwiftLint rule's name:
        | rule       |
        | force_cast |

  Rule: A custom rule can have a name that a rule of SwiftLint's no longer has

    variable_name is the old name of identifier_name. SwiftLint still takes it for that rule in
    disabled_rules, and goes on running the custom rule.

    Scenario: The old name in disabled_rules turns off SwiftLint's rule
      Given the .swiftlint.yml:
        """yaml
        custom_rules:
          variable_name:
            regex: 'tmp'
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules: [variable_name]
        custom_rules:
          variable_name:
            regex: 'tmp'
        """
      Then the change summary shows:
        | section          | rule            | line |
        | Rules turned off | identifier_name |      |

    Scenario: The Config Map has no warning about it
      Given the file .swiftlint.yml:
        """yaml
        custom_rules:
          variable_name:
            regex: 'tmp'
        """
      Then the Config Map warns about no custom rule in root

    # The app has no row for the custom rule, and doesn't count it:
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/268
    @wip
    Scenario: custom_rules in only_rules turns on the custom rule
      Given the file .swiftlint.yml:
        """yaml
        only_rules: [force_cast, custom_rules]
        custom_rules:
          no_dump:
            regex: 'dump\('
          variable_name:
            regex: 'tmp'
        """
      Then the Config Map shows these settings for root:
        | rule          | state           | detail | set by |
        | custom_rules  | on (only_rules) |        | root   |
        | force_cast    | on (only_rules) |        | root   |
        | no_dump       | on (only_rules) |        | root   |
        | variable_name | on (only_rules) |        | root   |
      And the Config Map says about root:
        | notice                                          |
        | Only 3 rules run here — only_rules set by root. |

    # Without the name in the root's file, the rule runs in Tests. The app plans to take it out:
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/189
    @wip
    Scenario: A migration leaves the name of a removed rule alone while a folder's file defines a rule by it
      Given SwiftLint 0.65.1 is installed
      And the .swiftlint.yml:
        """yaml
        disabled_rules: [valid_docs]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        custom_rules:
          valid_docs:
            regex: 'TODO'
        """
      Then the Migration Assistant, from SwiftLint 0.65.0, plans:
        | tag    | step                                                                      |
        | Manual | New rules available: legacy_swiftui_aspect_ratio. Consider enabling them. |

  Rule: Repairing a file whose lists clash starts no custom rule that the file disables

    # The app keeps custom_rules in only_rules, which turns no_print on:
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/191
    @wip
    Scenario: The others take the place of custom_rules
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
          - custom_rules
        disabled_rules:
          - no_print
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """
      When the app repairs the file
      Then the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
          - no_dump
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """
