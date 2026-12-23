Feature: What the app says changes between two versions of a .swiftlint.yml, or between two projects' files

  The change summary is what the app shows before it saves, and between two versions in Version History: the rules
  SwiftLint starts or stops running, and the settings and paths that change. Compare Configs and Branch Diff find the same
  differences between two files.

  Background:
    Given SwiftLint has these rules:
      | rule                       | kind     |
      | force_cast                 | standard |
      | identifier_name            | standard |
      | line_length                | standard |
      | todo                       | standard |
      | empty_count                | opt-in   |
      | shorthand_optional_binding | opt-in   |
      | unused_import              | analyzer |

  Rule: A rule is turned on or off by whether SwiftLint runs it, whichever list does it

    Scenario: Each list turns rules on and off
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        opt_in_rules:
          - empty_count
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules:
          - force_cast
        opt_in_rules:
          - shorthand_optional_binding
        analyzer_rules:
          - unused_import
        """
      Then the change summary shows:
        | section          | rule                       | line |
        | Rules turned on  | shorthand_optional_binding |      |
        | Rules turned on  | todo                       |      |
        | Rules turned on  | unused_import              |      |
        | Rules turned off | empty_count                |      |
        | Rules turned off | force_cast                 |      |

    Scenario: An opt-in rule in disabled_rules is off, even if opt_in_rules lists it
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
        """
      When the .swiftlint.yml becomes:
        """yaml
        opt_in_rules:
          - empty_count
        disabled_rules:
          - empty_count
        """
      Then the change summary shows:
        | section          | rule        | line |
        | Rules turned off | empty_count |      |

    Scenario: Listing a rule changes nothing if it was off already
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        """
      When the .swiftlint.yml becomes:
        """yaml
        reporter: json
        disabled_rules:
          - empty_count
        """
      Then the change summary shows no change in what SwiftLint checks

    Scenario: A rule's old name is the rule
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - if_let_shadowing
        variable_name:
          min_length: 2
        """
      When the .swiftlint.yml becomes:
        """yaml
        opt_in_rules:
          - shorthand_optional_binding
        identifier_name:
          min_length: 2
        """
      Then the change summary shows no change in what SwiftLint checks

    # The app's list of rules comes from the SwiftLint installed here, which may be older than the one a project uses.
    Scenario: A rule the app doesn't know is taken to be of the kind its list is for
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        """
      When the .swiftlint.yml becomes:
        """yaml
        reporter: json
        opt_in_rules:
          - a_newer_rule
        """
      Then the change summary shows:
        | section         | rule         | line |
        | Rules turned on | a_newer_rule |      |

  Rule: only_rules and all also change rules the file doesn't name

    Scenario: Adding only_rules turns off every other rule
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
        """
      When the .swiftlint.yml becomes:
        """yaml
        only_rules:
          - force_cast
          - empty_count
        """
      Then the change summary shows:
        | section          | rule            | line                                                |
        | Rules turned off | identifier_name |                                                     |
        | Rules turned off | line_length     |                                                     |
        | Rules turned off | todo            |                                                     |
        | Other changes    |                 | only_rules added: only the 2 rules it lists run now |

    Scenario: Removing only_rules turns the standard rules back on
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
          - empty_count
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules:
          - todo
        """
      Then the change summary shows:
        | section          | rule            | line                                                                                  |
        | Rules turned on  | identifier_name |                                                                                       |
        | Rules turned on  | line_length     |                                                                                       |
        | Rules turned off | empty_count     |                                                                                       |
        | Other changes    |                 | only_rules removed: SwiftLint's default rules run again, plus any opt-in rules listed |

    Scenario: A rule that joins only_rules is just turned on
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        """
      When the .swiftlint.yml becomes:
        """yaml
        only_rules:
          - force_cast
          - empty_count
        """
      Then the change summary shows:
        | section         | rule        | line |
        | Rules turned on | empty_count |      |

    Scenario: An analyzer rule in analyzer_rules stays on beside only_rules
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
          - todo
        """
      When the .swiftlint.yml becomes:
        """yaml
        only_rules:
          - force_cast
        analyzer_rules:
          - unused_import
        """
      Then the change summary shows:
        | section          | rule          | line |
        | Rules turned on  | unused_import |      |
        | Rules turned off | todo          |      |

    Scenario: An empty only_rules is no list at all
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
        """
      When the .swiftlint.yml becomes:
        """yaml
        only_rules: []
        opt_in_rules:
          - empty_count
        """
      Then the change summary shows no change in what SwiftLint checks

    Scenario: all turns on every opt-in rule, but no analyzer rule
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
        """
      When the .swiftlint.yml becomes:
        """yaml
        opt_in_rules:
          - all
        """
      Then the change summary shows:
        | section         | rule                       | line                                           |
        | Rules turned on | shorthand_optional_binding |                                                |
        | Other changes   |                            | opt_in_rules: all — every opt-in rule runs now |

  Rule: A rule's settings are compared one by one

    Scenario: Each setting that changes gets a line
      Given the .swiftlint.yml:
        """yaml
        force_cast:
          severity: warning
        line_length:
          warning: 160
          ignores_urls: true
        """
      When the .swiftlint.yml becomes:
        """yaml
        force_cast:
          severity: error
        line_length:
          warning: 120
          error: 200
        """
      Then the change summary shows:
        | section          | rule        | line                             |
        | Settings changed | force_cast  | severity: warning → error        |
        | Settings changed | line_length | error: set to 200                |
        | Settings changed | line_length | ignores_urls: removed (was true) |
        | Settings changed | line_length | warning: 160 → 120               |

    Scenario Outline: A rule's limits are the same however they are written, such as <written>
      Given the .swiftlint.yml:
        """yaml
        <written>
        """
      When the .swiftlint.yml becomes:
        """yaml
        line_length:
          warning: 120
          error: <error>
        """
      Then the change summary shows:
        | section          | rule        | line            |
        | Settings changed | line_length | error: <change> |

      Examples:
        | written                                 | error | change     |
        | line_length: 120                        | 200   | set to 200 |
        | line_length: [120, 180]                 | 200   | 180 → 200  |
        | line_length: {warning: 120, error: 180} | 200   | 180 → 200  |

    Scenario: A rule that is turned off isn't also listed for its settings
      Given the .swiftlint.yml:
        """yaml
        line_length:
          warning: 160
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules:
          - line_length
        """
      Then the change summary shows:
        | section          | rule        | line |
        | Rules turned off | line_length |      |

    Scenario: Settings count even if the rule stays off
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - line_length
        line_length:
          warning: 160
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules:
          - line_length
        line_length:
          warning: 120
        """
      Then the change summary shows:
        | section          | rule        | line               |
        | Settings changed | line_length | warning: 160 → 120 |

    Scenario: A severity on its own is a setting
      Given the .swiftlint.yml:
        """yaml
        force_cast: warning
        """
      When the .swiftlint.yml becomes:
        """yaml
        force_cast: error
        """
      Then the change summary shows:
        | section          | rule       | line                      |
        | Settings changed | force_cast | severity: warning → error |

    Scenario: A severity is the same on its own or in a block
      Given the .swiftlint.yml:
        """yaml
        force_cast: error
        """
      When the .swiftlint.yml becomes:
        """yaml
        force_cast:
          severity: error
        """
      Then the change summary shows no change in what SwiftLint checks

    Scenario: A rule that is turned off isn't also listed for a severity on its own
      Given the .swiftlint.yml:
        """yaml
        force_cast: error
        """
      When the user turns off the standard rule force_cast
      Then the change summary shows:
        | section          | rule       | line |
        | Rules turned off | force_cast |      |

  Rule: What a parent_config sets counts where the file doesn't say otherwise

    Scenario: Taking a rule's settings out leaves the parent's
      Given the file team.yml:
        """yaml
        line_length: 160
        excluded:
          - Pods
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        line_length: 120
        excluded:
          - Pods
          - Generated
        """
      When the .swiftlint.yml becomes:
        """yaml
        parent_config: team.yml
        """
      Then the change summary shows:
        | section          | rule        | line                          |
        | Settings changed | line_length | warning: 120 → 160            |
        | Paths            |             | No longer excluded: Generated |

  Rule: Paths are compared by what SwiftLint looks at

    Scenario: Paths that join or leave a list
      Given the .swiftlint.yml:
        """yaml
        included:
          - Sources
          - Tools
        excluded:
          - Pods
        """
      When the .swiftlint.yml becomes:
        """yaml
        included:
          - Sources
          - Tests
        excluded:
          - Build
          - Generated
        """
      Then the change summary shows:
        | section | rule | line                           |
        | Paths   |      | Now excluded: Build, Generated |
        | Paths   |      | No longer excluded: Pods       |
        | Paths   |      | Now included: Tests            |
        | Paths   |      | No longer included: Tools      |

    Scenario: The first path in included leaves every other path out
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        """
      When the .swiftlint.yml becomes:
        """yaml
        reporter: json
        included:
          - Sources
        """
      Then the change summary shows:
        | section | rule | line                                     |
        | Paths   |      | Only these paths are linted now: Sources |

    Scenario: Without included, SwiftLint looks everywhere
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        included:
          - Sources
        """
      When the .swiftlint.yml becomes:
        """yaml
        reporter: json
        """
      Then the change summary shows:
        | section | rule | line                                         |
        | Paths   |      | included removed: every path is linted again |

  Rule: A custom rule is listed when it starts or stops while others go on running

    A change that starts the first one, or stops the last, is a change to custom_rules, which stands for them all.

    Scenario: custom_rules joins an only_rules that names one of them
      Given the .swiftlint.yml:
        """yaml
        only_rules: [no_print]
        custom_rules:
          no_print:
            regex: print
          no_dump:
            regex: dump
        """
      When the .swiftlint.yml becomes:
        """yaml
        only_rules: [no_print, custom_rules]
        custom_rules:
          no_print:
            regex: print
          no_dump:
            regex: dump
        """
      Then the change summary shows:
        | section         | rule    | line |
        | Rules turned on | no_dump |      |

    Scenario: custom_rules leaves an only_rules that names none of them
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast, custom_rules]
        custom_rules:
          no_print:
            regex: print
        """
      When the .swiftlint.yml becomes:
        """yaml
        only_rules: [force_cast]
        custom_rules:
          no_print:
            regex: print
        """
      Then the change summary shows:
        | section          | rule         | line |
        | Rules turned off | custom_rules |      |

  Rule: Any other option is listed by its name

    Scenario: An option with one value shows both, and any other only that it changed
      Given the .swiftlint.yml:
        """yaml
        warning_threshold: 5
        custom_rules:
          no_print:
            regex: print
        """
      When the .swiftlint.yml becomes:
        """yaml
        reporter: json
        strict: true
        warning_threshold: 10
        custom_rules:
          no_print:
            regex: "print\\("
        """
      Then the change summary shows:
        | section       | rule | line                      |
        | Other changes |      | reporter: default → json  |
        | Other changes |      | custom_rules changed      |
        | Other changes |      | strict added              |
        | Other changes |      | warning_threshold: 5 → 10 |

  Rule: A change only to how the file is written is no change

    Scenario: Comments, order and layout don't count
      Given the .swiftlint.yml:
        """yaml
        disabled_rules: [todo, force_cast]
        line_length: {warning: 120, error: 200}
        """
      When the .swiftlint.yml becomes:
        """yaml
        # Agreed by the team.
        line_length:
          error: 200
          warning: 120

        disabled_rules:
          - force_cast
          - todo
        """
      Then the change summary shows no change in what SwiftLint checks

  Rule: A file SwiftLint ignores is compared as SwiftLint's default rules

    SwiftLint ignores a file that has only_rules beside opt_in_rules or disabled_rules, with every setting in it, and
    runs its standard rules (issue 83).

    Scenario: A repair turns off the standard rules that only_rules doesn't list
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      When the app repairs the file
      Then the change summary shows:
        | section          | rule            | line                                                                                                                                                         |
        | Rules turned on  | empty_count     |                                                                                                                                                              |
        | Rules turned off | identifier_name |                                                                                                                                                              |
        | Rules turned off | line_length     |                                                                                                                                                              |
        | Rules turned off | todo            |                                                                                                                                                              |
        | Other changes    |                 | SwiftLint ignored the file before, since only_rules clashed with another list, and ran its default rules. Now it runs only the 2 rules that only_rules lists |

    Scenario: A repair brings in the file's settings, paths and options
      Given the .swiftlint.yml:
        """yaml
        included:
          - Sources
        reporter: json
        force_cast: warning
        only_rules:
          - force_cast
          - identifier_name
          - line_length
          - todo
        disabled_rules:
          - todo
        """
      When the app repairs the file
      Then the change summary shows:
        | section          | rule       | line                                                                                                                                                         |
        | Rules turned off | todo       |                                                                                                                                                              |
        | Settings changed | force_cast | severity: default → warning                                                                                                                                  |
        | Paths            |            | Only these paths are linted now: Sources                                                                                                                     |
        | Other changes    |            | SwiftLint ignored the file before, since only_rules clashed with another list, and ran its default rules. Now it runs only the 3 rules that only_rules lists |
        | Other changes    |            | reporter: default → json                                                                                                                                     |

    Scenario: A file SwiftLint starts to ignore runs the standard rules
      Given the .swiftlint.yml:
        """yaml
        excluded:
          - Pods
        only_rules:
          - force_cast
          - empty_count
        """
      When the .swiftlint.yml becomes:
        """yaml
        excluded:
          - Pods
        only_rules:
          - force_cast
          - empty_count
        disabled_rules:
          - todo
        """
      Then the change summary shows:
        | section          | rule            | line                                                                                                   |
        | Rules turned on  | identifier_name |                                                                                                        |
        | Rules turned on  | line_length     |                                                                                                        |
        | Rules turned on  | todo            |                                                                                                        |
        | Rules turned off | empty_count     |                                                                                                        |
        | Paths            |                 | No longer excluded: Pods                                                                               |
        | Other changes    |                 | SwiftLint ignores the file now, since only_rules clashes with another list, and runs its default rules |

    Scenario: Nothing changes while SwiftLint ignores the file
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      When the .swiftlint.yml becomes:
        """yaml
        only_rules:
          - todo
        disabled_rules:
          - line_length
        """
      Then the change summary shows no change in what SwiftLint checks

  Rule: Compare Configs finds the same differences, and says which project has what

    Scenario: Rules and settings
      Given the .swiftlint.yml of Server:
        """yaml
        opt_in_rules:
          - empty_count
        line_length:
          warning: 160
          ignores_urls: true
        """
      And the .swiftlint.yml of Client:
        """yaml
        disabled_rules:
          - todo
        analyzer_rules:
          - unused_import
        force_cast:
          severity: warning
        line_length:
          warning: 120
        """
      Then Compare Configs shows:
        | section              | rule          | line                                     |
        | Runs only with Left  | empty_count   |                                          |
        | Runs only with Left  | todo          |                                          |
        | Runs only with Right | unused_import |                                          |
        | Set Differently      | force_cast    | severity: Server default, Client warning |
        | Set Differently      | line_length   | ignores_urls: only Server sets it (true) |
        | Set Differently      | line_length   | warning: Server 160, Client 120          |

    Scenario: Rules neither file names
      Given the .swiftlint.yml of Server:
        """yaml
        disabled_rules:
          - todo
        """
      And the .swiftlint.yml of Client:
        """yaml
        only_rules:
          - force_cast
        """
      Then Compare Configs shows:
        | section             | rule            | line                                               |
        | Runs only with Left | identifier_name |                                                    |
        | Runs only with Left | line_length     |                                                    |
        | Other Settings      |                 | only_rules added: only the 1 rule it lists run now |

    Scenario: A file SwiftLint ignores is compared as the default rules
      Given the .swiftlint.yml of Server:
        """yaml
        included:
          - Sources
        line_length: 160
        only_rules:
          - force_cast
        opt_in_rules:
          - empty_count
        """
      And the .swiftlint.yml of Client:
        """yaml
        included:
          - Sources
        line_length: 120
        opt_in_rules:
          - empty_count
        """
      Then Compare Configs shows:
        | section              | rule        | line                                                                                                         |
        | Runs only with Right | empty_count |                                                                                                              |
        | Set Differently      | line_length | warning: only Client sets it (120)                                                                           |
        | Paths                |             | Client lints only Sources; Server lints every path                                                           |
        | Other Settings       |             | SwiftLint ignores the file of Server, since only_rules clashes with another list, and runs its default rules |

    Scenario: Paths and other options
      Given the .swiftlint.yml of Server:
        """yaml
        excluded:
          - Pods
          - Build
        included:
          - Sources
        """
      And the .swiftlint.yml of Client:
        """yaml
        excluded:
          - Pods
          - Generated
        reporter: json
        """
      Then Compare Configs shows:
        | section        | rule | line                                               |
        | Paths          |      | Excluded only in Server: Build                     |
        | Paths          |      | Excluded only in Client: Generated                 |
        | Paths          |      | Server lints only Sources; Client lints every path |
        | Other Settings |      | reporter: default → json                           |

    Scenario: The same rules, written differently
      Given the .swiftlint.yml of Server:
        """yaml
        disabled_rules: [variable_name]
        line_length: 120
        """
      And the .swiftlint.yml of Client:
        """yaml
        line_length:
          warning: 120
        disabled_rules:
          - identifier_name
        """
      Then Compare Configs shows no differences
