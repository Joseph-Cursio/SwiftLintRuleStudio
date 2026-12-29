Feature: Whether a rule runs under a .swiftlint.yml
  Nearly every screen asks this: the rule browser, Rule Detail, the dashboard, the health score and Rule Audit.
  SwiftLint decides it from the config's rule lists and the rule's kind, and the app reads them the same way. A
  standard rule is on until a config turns it off. An opt-in or analyzer rule is off until a config lists it.

  The runs column is the app's answer. SwiftLint gives the same one, except where a comment says what it does instead:
  in the scenarios tagged @undecided, and for a file it rejects. An analyzer rule that runs does so only under
  "swiftlint analyze", never "swiftlint lint".

  Apart from the files a .swiftlint.yml pulls in, one file is read on its own here. How nested configs combine is for a
  feature of its own.

  Rule: Without only_rules, a rule's kind decides whether it starts on or off

    Scenario: A config with no rule lists runs the standard rules only
      Given the .swiftlint.yml:
        """yaml
        included: [Sources]
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | yes  |
        | empty_count   | opt-in   | no   |
        | unused_import | analyzer | no   |

    Scenario: Each list switches on or off only the rules it names
      Given the .swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        opt_in_rules: [empty_count]
        analyzer_rules: [unused_import]
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | no   |
        | line_length   | standard | yes  |
        | empty_count   | opt-in   | yes  |
        | explicit_init | opt-in   | no   |
        | unused_import | analyzer | yes  |
        | explicit_self | analyzer | no   |

    Scenario: Settings for a rule don't turn it on
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        empty_count:
          severity: error
        unused_import:
          severity: error
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | line_length   | standard | yes  |
        | empty_count   | opt-in   | no   |
        | unused_import | analyzer | no   |

    Scenario: "all" turns on every rule of the list's kind
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules: [all]
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | yes  |
        | empty_count   | opt-in   | yes  |
        | explicit_init | opt-in   | yes  |
        | unused_import | analyzer | no   |

    Scenario: A rule in the list of the other kind runs too
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules: [unused_import]
        analyzer_rules: [empty_count]
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | unused_import | analyzer | yes  |
        | empty_count   | opt-in   | yes  |

  Rule: disabled_rules turns a rule off, whatever else lists it

    # Compare Configs and the change summary (ConfigChangeSummary) read it this way too. The rule toggles didn't until
    # pull request 127.
    Scenario: A rule listed as both on and off is off
      Given the .swiftlint.yml:
        """yaml
        disabled_rules: [empty_count, unused_import]
        opt_in_rules: [empty_count, explicit_init]
        analyzer_rules: [unused_import, explicit_self]
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | empty_count   | opt-in   | no   |
        | explicit_init | opt-in   | yes  |
        | unused_import | analyzer | no   |
        | explicit_self | analyzer | yes  |

  Rule: A non-empty only_rules is an allowlist, joined with analyzer_rules

    Scenario: Only the listed rules run, whatever their kind
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast, empty_count, unused_import]
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | yes  |
        | line_length   | standard | no   |
        | empty_count   | opt-in   | yes  |
        | explicit_init | opt-in   | no   |
        | unused_import | analyzer | yes  |
        | explicit_self | analyzer | no   |

    Scenario: The rules in analyzer_rules run beside it
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        analyzer_rules: [unused_import]
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | yes  |
        | line_length   | standard | no   |
        | unused_import | analyzer | yes  |
        | explicit_self | analyzer | no   |

    Scenario: A listed rule runs whatever its own settings say
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        force_cast: false
        """
      Then these rules run or not:
        | rule       | kind     | runs |
        | force_cast | standard | yes  |

    Scenario: An empty only_rules is no list at all
      Given the .swiftlint.yml:
        """yaml
        only_rules: []
        opt_in_rules: [empty_count]
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | yes  |
        | empty_count   | opt-in   | yes  |
        | explicit_init | opt-in   | no   |

    # SwiftLint rejects this file, so today it runs its defaults. The app warns about that, and shows each rule as the
    # repair it offers will leave it (issue 83).
    Scenario: A file SwiftLint rejects shows what its repair will run
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast, line_length]
        opt_in_rules: [empty_count]
        disabled_rules: [line_length]
        """
      Then these rules run or not:
        | rule        | kind     | runs |
        | force_cast  | standard | yes  |
        | line_length | standard | no   |
        | empty_count | opt-in   | yes  |
        | todo        | standard | no   |

  Rule: A deprecated name in a list is the rule's current name

    variable_name is now identifier_name, and if_let_shadowing is now shorthand_optional_binding.

    Scenario: disabled_rules turns the renamed rule off, even where opt_in_rules has its current name
      Given the .swiftlint.yml:
        """yaml
        disabled_rules: [variable_name, if_let_shadowing]
        opt_in_rules: [shorthand_optional_binding]
        """
      Then these rules run or not:
        | rule                       | kind     | runs |
        | identifier_name            | standard | no   |
        | shorthand_optional_binding | opt-in   | no   |

    Scenario: opt_in_rules turns the renamed rule on
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules: [if_let_shadowing]
        """
      Then these rules run or not:
        | rule                       | kind   | runs |
        | shorthand_optional_binding | opt-in | yes  |

    Scenario: only_rules allows the renamed rule
      Given the .swiftlint.yml:
        """yaml
        only_rules: [variable_name]
        """
      Then these rules run or not:
        | rule            | kind     | runs |
        | identifier_name | standard | yes  |
        | force_cast      | standard | no   |

  Rule: A list can be written as a single rule, left empty, or go by its old name

    Scenario: A single rule is a list of one
      Given the .swiftlint.yml:
        """yaml
        disabled_rules: force_cast
        opt_in_rules: empty_count
        analyzer_rules: unused_import
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | no   |
        | empty_count   | opt-in   | yes  |
        | unused_import | analyzer | yes  |

    Scenario: A list with every entry commented out is no list
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          # - line_length
        opt_in_rules:
          # - empty_count
        """
      Then these rules run or not:
        | rule        | kind     | runs |
        | force_cast  | standard | yes  |
        | line_length | standard | yes  |
        | empty_count | opt-in   | no   |

    Scenario: enabled_rules is the old name of opt_in_rules
      Given the .swiftlint.yml:
        """yaml
        enabled_rules: [empty_count]
        """
      Then these rules run or not:
        | rule          | kind   | runs |
        | empty_count   | opt-in | yes  |
        | explicit_init | opt-in | no   |

    Scenario: enabled_rules counts for nothing beside opt_in_rules
      Given the .swiftlint.yml:
        """yaml
        enabled_rules: [empty_count]
        opt_in_rules: [explicit_init]
        """
      Then these rules run or not:
        | rule          | kind   | runs |
        | empty_count   | opt-in | no   |
        | explicit_init | opt-in | yes  |

  Rule: The files a .swiftlint.yml pulls in count too

    SwiftLint reads a parent_config before the file and a child_config after it, and the later one wins.

    Scenario: A parent_config turns rules on and off
      Given the file team.yml:
        """yaml
        disabled_rules: [identifier_name, todo]
        opt_in_rules: [empty_count]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        opt_in_rules: [todo]
        """
      Then these rules run or not:
        | rule            | kind     | runs |
        | identifier_name | standard | no   |
        | todo            | standard | yes  |
        | empty_count     | opt-in   | yes  |
        | force_cast      | standard | yes  |

    Scenario: The file's lists add to a parent_config's only_rules, and take from it
      Given the file team.yml:
        """yaml
        only_rules: [force_cast, line_length]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        opt_in_rules: [empty_count]
        disabled_rules: [line_length]
        """
      Then these rules run or not:
        | rule        | kind     | runs |
        | force_cast  | standard | yes  |
        | line_length | standard | no   |
        | empty_count | opt-in   | yes  |
        | todo        | standard | no   |

    Scenario: A child_config overrides the file
      Given the file strict.yml:
        """yaml
        disabled_rules: [empty_count]
        opt_in_rules: [todo]
        """
      And the .swiftlint.yml:
        """yaml
        child_config: strict.yml
        opt_in_rules: [empty_count]
        disabled_rules: [todo]
        """
      Then these rules run or not:
        | rule        | kind     | runs |
        | empty_count | opt-in   | no   |
        | todo        | standard | yes  |

  Rule: Beneath an only_rules, custom_rules is on while any custom rule runs

    custom_rules stands for the custom rules a file defines. SwiftLint puts their names in only_rules when it reads the
    file, and goes by the names from then on (issue 221). Without only_rules, custom_rules is like any other rule.

    Scenario Outline: Naming a custom rule is enough
      Given the .swiftlint.yml:
        """yaml
        only_rules: [<listed>]
        custom_rules:
          no_print:
            regex: 'print\('
        """
      Then these rules run or not:
        | rule         | kind     | runs   |
        | custom_rules | standard | <runs> |

      Examples:
        | listed       | runs |
        | custom_rules | yes  |
        | no_print     | yes  |
        | force_cast   | no   |

    Scenario Outline: The file's lists change only what they name in a parent_config's only_rules
      Given the file team.yml:
        """yaml
        only_rules: [<parent>]
        custom_rules:
          no_print:
            regex: 'print\('
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        <list>: [<listed>]
        """
      Then these rules run or not:
        | rule         | kind     | runs   |
        | custom_rules | standard | <runs> |

      Examples:
        | parent                   | list           | listed                 | runs |
        | force_cast, custom_rules | disabled_rules | custom_rules           | yes  |
        | force_cast, custom_rules | disabled_rules | custom_rules, no_print | no   |
        | force_cast               | opt_in_rules   | custom_rules           | no   |
        | force_cast               | opt_in_rules   | custom_rules, no_print | yes  |

  Rule: The app says when SwiftLint ignores the file, for a reason the app can't repair

    One file that SwiftLint can't use is enough for it to ignore them all: the .swiftlint.yml and every one it pulls in.
    It lints with its defaults then. The rules still show as the .swiftlint.yml has them, since that is what a change
    works on, and a warning above every section but the Config Map gives the reason (issue 305). The Config Map has a
    notice of its own.

    Scenario: A file it pulls in isn't valid YAML
      Given the file base.yml:
        """yaml
        disabled_rules: [x
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: base.yml
        disabled_rules: [todo]
        """
      Then the app warns that SwiftLint ignores the file, since "base.yml can't be opened, or isn't valid YAML."
      And these rules run or not:
        | rule | kind     | runs |
        | todo | standard | no   |

    Scenario Outline: SwiftLint refuses a file it pulls in
      Given the file base.yml:
        """yaml
        <base>
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: base.yml
        disabled_rules: [todo]
        """
      Then the app warns that SwiftLint ignores the file, since "<reason>"

      Examples:
        | base                                                              | reason                                                                                                                                                  |
        | parent_config: .swiftlint.yml                                     | .swiftlint.yml and base.yml pull each other in, in a circle, with `parent_config` or `child_config`.                                                    |
        | child_config: other.yml                                           | base.yml has more than one child, .swiftlint.yml and other.yml, counting each config that names it in `parent_config`. SwiftLint allows one.             |
        | {only_rules: [todo], disabled_rules: [todo]}                      | base.yml has `only_rules` together with `opt_in_rules` or `disabled_rules`.                                                                           |
        | {if_let_shadowing: warning, shorthand_optional_binding: warning}  | base.yml has settings for `shorthand_optional_binding` under more than one of its names.                                                                 |

    Scenario: In a temporary folder, SwiftLint ignores only what the file pulls in
      Given the project is in a temporary folder
      And the file base.yml:
        """yaml
        parent_config: .swiftlint.yml
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: base.yml
        disabled_rules: [todo]
        """
      Then the app warns that SwiftLint ignores only what the file pulls in, since ".swiftlint.yml and base.yml pull each other in, in a circle, with `parent_config` or `child_config`."
      And these rules run or not:
        | rule | kind     | runs |
        | todo | standard | no   |

    Scenario: The file has settings for a rule under two of its names
      Given the .swiftlint.yml:
        """yaml
        if_let_shadowing: warning
        shorthand_optional_binding: error
        """
      Then the app warns that SwiftLint ignores the file, since ".swiftlint.yml has settings for `shorthand_optional_binding` under more than one of its names."

    # SwiftLint may count these two references as one or as two. That changes from run to run.
    Scenario: SwiftLint ignores the file on some runs only
      Given the file shared/one.yml:
        """yaml
        child_config: two.yml
        """
      And the file shared/two.yml:
        """yaml
        child_config: three.yml
        """
      And the file shared/three.yml:
        """yaml
        parent_config: two.yml
        """
      And the .swiftlint.yml:
        """yaml
        child_config: shared/one.yml
        """
      Then the app warns that SwiftLint ignores the file on some runs, since "shared/two.yml and shared/three.yml name each other, as parent and child, which SwiftLint takes for two references on some runs."

    # The SwiftLint built into the Explorer always counts them as one (issue 352).
    Scenario: The Explorer edition uses such a file on every run
      Given the app is the Explorer edition
      And the file shared/one.yml:
        """yaml
        child_config: two.yml
        """
      And the file shared/two.yml:
        """yaml
        child_config: three.yml
        """
      And the file shared/three.yml:
        """yaml
        parent_config: two.yml
        """
      And the .swiftlint.yml:
        """yaml
        child_config: shared/one.yml
        """
      Then the app doesn't warn that SwiftLint ignores the file

    # SwiftLint keeps a copy of each file it fetches, and goes by that when it can't fetch it again.
    Scenario: SwiftLint couldn't fetch a file from the web, and has no copy
      Given the .swiftlint.yml:
        """yaml
        parent_config: https://example.com/base.yml
        disabled_rules: [todo]
        """
      When the user analyzes the project, and SwiftLint reports nothing
      Then the app warns that SwiftLint ignores the file, since "SwiftLint couldn't fetch https://example.com/base.yml when it last linted here, or couldn't save it, and has no copy from before."

    Scenario: SwiftLint has yet to fetch a file from the web
      Given the .swiftlint.yml:
        """yaml
        parent_config: https://example.com/base.yml
        disabled_rules: [todo]
        """
      Then the app doesn't warn that SwiftLint ignores the file

    Scenario: SwiftLint can use every file, though one isn't there
      Given the file base.yml:
        """yaml
        parent_config: missing.yml
        opt_in_rules: [empty_count]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: base.yml
        disabled_rules: [todo]
        """
      Then the app doesn't warn that SwiftLint ignores the file

  Rule: In this config the app and SwiftLint disagree

    It is a case in issue 128, which says what decides it on both sides.

    # Case 4. SwiftLint has no such setting. It warns that the setting is invalid, and runs every one of these rules.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/128
    @undecided
    Scenario: A rule's own settings can turn it off
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules: [empty_count]
        analyzer_rules: [unused_import]
        force_cast: false
        line_length:
          enabled: false
        empty_count:
          enabled: false
        unused_import:
          enabled: false
        """
      Then these rules run or not:
        | rule          | kind     | runs |
        | force_cast    | standard | no   |
        | line_length   | standard | no   |
        | empty_count   | opt-in   | no   |
        | unused_import | analyzer | no   |
