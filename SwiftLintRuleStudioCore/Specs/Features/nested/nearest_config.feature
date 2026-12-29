Feature: Which .swiftlint.yml files apply in a folder
  A project can have a .swiftlint.yml in any of its folders. The Config Map lists the folders that have one, says which
  files apply in each, and names the file that decided each setting. The project's own file, at its top, is the root.

  The Config Map lists only folders that have a file. What these scenarios say about a folder without one is what the
  app works out for it, though no screen shows it yet.

  Rule: A folder gets the root's settings, and those of the nearest file at or above it

    Scenario: The nearest file's settings win over the root's
      Given SwiftLint has these rules:
        | rule             | kind     |
        | empty_count      | opt-in   |
        | force_cast       | standard |
        | line_length      | standard |
        | type_body_length | standard |
      And the file .swiftlint.yml:
        """yaml
        opt_in_rules: [empty_count]
        line_length: 120
        type_body_length: 300
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [empty_count, force_cast]
        line_length: 200
        """
      Then the Config Map lists these folders:
        | folder | notes                     |
        | root   | +1 opt-in, 2 configured   |
        | Tests  | -2 disabled, 1 configured |
      And the layer chain for root is "root"
      And the Config Map shows these settings for root:
        | rule             | state       | detail | set by |
        | empty_count      | on (opt-in) |        | root   |
        | line_length      | configured  |        | root   |
        | type_body_length | configured  |        | root   |
      And the layer chain for Tests is "root ▸ Tests"
      And the Config Map shows these settings for Tests:
        | rule             | state          | detail         | set by |
        | empty_count      | off (disabled) |                | Tests  |
        | force_cast       | off (disabled) |                | Tests  |
        | line_length      | configured     | overrides root | Tests  |
        | type_body_length | configured     |                | root   |
      And the Config Map has nothing to say about Tests

    Scenario: A folder with no file of its own gets what the folder above it gets
      Given the file .swiftlint.yml:
        """yaml
        opt_in_rules: [empty_count]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      Then the layer chain for Tests/Helpers is "root ▸ Tests"
      And the Config Map shows these settings for Tests/Helpers:
        | rule        | state          | detail | set by |
        | empty_count | on (opt-in)    |        | root   |
        | force_cast  | off (disabled) |        | Tests  |
      And the Config Map says about Tests/Helpers:
        | notice                                             |
        | No config in this folder — it inherits from Tests. |
      And the layer chain for Sources is "root"
      And the Config Map says about Sources:
        | notice                                            |
        | No config in this folder — it inherits from root. |

    Scenario: A value SwiftLint rejects leaves what the root sets
      Given the file .swiftlint.yml:
        """yaml
        force_cast: warning
        force_try: warning
        function_body_length: 40
        line_length: 90
        nesting: {type_level: 3}
        todo: error
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        force_cast: true
        force_try: 130
        function_body_length: error
        line_length:
        nesting: {type_level: 2, ignore_coding_keys: 1}
        todo: 'false'
        """
      # For line_length nothing at all stands for its defaults.
      Then the Config Map shows these settings for Tests:
        | rule                 | state      | detail         | set by |
        | force_cast           | warning    |                | root   |
        | force_try            | warning    |                | root   |
        | function_body_length | configured |                | root   |
        | line_length          | enabled    | overrides root | Tests  |
        | nesting              | configured |                | root   |
        | todo                 | error      |                | root   |

    # An older version of the app wrote such a block. SwiftLint doesn't know it.
    Scenario: A rules block in the folder's file doesn't count
      Given the file .swiftlint.yml:
        """yaml
        force_cast: warning
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        rules:
          force_cast: false
        todo: error
        """
      Then the Config Map shows these settings for Tests:
        | rule       | state   | detail | set by |
        | force_cast | warning |        | root   |
        | todo       | error   |        | Tests  |

    Scenario: Files between the root and the nearest are skipped
      Given the file .swiftlint.yml:
        """yaml
        opt_in_rules: [empty_count]
        """
      And the file Sources/.swiftlint.yml:
        """yaml
        disabled_rules: [empty_count]
        """
      And the file Sources/Legacy/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      Then the Config Map lists these folders:
        | folder  | notes                         |
        | root    | +1 opt-in                     |
        | Sources | -1 disabled                   |
        | Legacy  | -1 disabled, replaces Sources |
      And the layer chain for Sources/Legacy is "root ▸ Legacy"
      And the Config Map shows these settings for Sources/Legacy:
        | rule        | state          | detail | set by |
        | empty_count | on (opt-in)    |        | root   |
        | force_cast  | off (disabled) |        | Legacy |
      And the Config Map says about Sources/Legacy:
        | notice                                                                                                              |
        | Sources's config doesn't apply here — SwiftLint applies only the root config and the nearest nested config, Legacy. |

    # SwiftLint reads analyzer_rules as another opt_in_rules, so it turns the rule back on. Until issue 179 was fixed, the
    # Config Map showed such a rule as off.
    Scenario: The nearest file's analyzer_rules turn back on a rule the root turns off
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [unused_import, unused_declaration]
        """
      And the file Sources/.swiftlint.yml:
        """yaml
        analyzer_rules: [unused_import]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        analyzer_rules: [unused_import]
        disabled_rules: [unused_import]
        """
      Then the Config Map shows these settings for Sources:
        | rule               | state          | detail | set by  |
        | unused_declaration | off (disabled) |        | root    |
        | unused_import      | analyzer       |        | Sources |
      And the Config Map shows these settings for Tests:
        | rule               | state          | detail | set by |
        | unused_declaration | off (disabled) |        | root   |
        | unused_import      | off (disabled) |        | Tests  |

    Scenario: Without a root, the nearest file applies alone
      Given the file Sources/.swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      Then the layer chain for Sources is "Sources"
      And the Config Map shows these settings for Sources:
        | rule | state          | detail | set by  |
        | todo | off (disabled) |        | Sources |
      And the Config Map says about Scripts:
        | notice                                                              |
        | No config in this folder — it inherits from the SwiftLint defaults. |

    Scenario: Files in folders of dependencies and builds aren't listed
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file Pods/Charts/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      Then the Config Map lists these folders:
        | folder | notes       |
        | root   | -1 disabled |

  Rule: A nested only_rules takes the place of the root's lists, and nested lists change a root's only_rules

    Scenario: only_rules in the nearest file
      Given the file .swiftlint.yml:
        """yaml
        opt_in_rules: [empty_count]
        line_length: 120
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        only_rules: [force_cast, todo]
        """
      Then the Config Map shows these settings for Tests:
        | rule        | state                   | detail | set by |
        | force_cast  | on (only_rules)         |        | Tests  |
        | line_length | off (not in only_rules) |        | root   |
        | todo        | on (only_rules)         |        | Tests  |
      And the Config Map says about Tests:
        | notice                                           |
        | Only 2 rules run here — only_rules set by Tests. |

    Scenario: only_rules in the root
      Given the file .swiftlint.yml:
        """yaml
        only_rules: [force_cast, todo]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        opt_in_rules: [empty_count]
        """
      Then the Config Map shows these settings for Tests:
        | rule        | state           | detail | set by |
        | empty_count | on (opt-in)     |        | Tests  |
        | force_cast  | on (only_rules) |        | root   |
        | todo        | off (disabled)  |        | Tests  |
      And the Config Map says about Tests:
        | notice                                          |
        | Only 2 rules run here — only_rules set by root. |

  Rule: custom_rules shows as on where custom rules run, and beneath only_rules each one counts by name

    # While custom_rules is in the list, SwiftLint adds the names of the custom rules each file defines as it reads that
    # file. After that each name counts by itself. Until issue 265 was fixed, the Config Map took it for one rule.
    Background:
      Given the file ../Shared/base.yml:
        """yaml
        only_rules: [force_cast, custom_rules]
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """

    Scenario: Disabling custom_rules leaves them running, so it shows as on
      Given the file .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        disabled_rules: [custom_rules]
        """
      Then the Config Map shows these settings for root:
        | rule         | state           | detail | set by             |
        | custom_rules | on (only_rules) |        | ../Shared/base.yml |
        | force_cast   | on (only_rules) |        | ../Shared/base.yml |
        | no_dump      | on (only_rules) |        | ../Shared/base.yml |
        | no_print     | on (only_rules) |        | ../Shared/base.yml |
      And the Config Map says about root:
        | notice                                                        |
        | Only 3 rules run here — only_rules set by ../Shared/base.yml. |

    Scenario: It shows as off once each of them is disabled by name
      Given the file .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        disabled_rules: [no_dump]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [no_print]
        """
      Then the Config Map shows these settings for root:
        | rule         | state           | detail | set by             |
        | custom_rules | on (only_rules) |        | ../Shared/base.yml |
        | force_cast   | on (only_rules) |        | ../Shared/base.yml |
        | no_dump      | off (disabled)  |        | root               |
        | no_print     | on (only_rules) |        | ../Shared/base.yml |
      And the Config Map shows these settings for Tests:
        | rule         | state           | detail | set by             |
        | custom_rules | off (disabled)  |        | Tests              |
        | force_cast   | on (only_rules) |        | ../Shared/base.yml |
        | no_dump      | off (disabled)  |        | root               |
        | no_print     | off (disabled)  |        | Tests              |
      And the Config Map says about Tests:
        | notice                                                        |
        | Only 1 rule runs here — only_rules set by ../Shared/base.yml. |

    Scenario: Turning custom_rules on starts none of another file's
      Given the file .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        custom_rules:
          no_print:
            regex: 'print\('
        """
      And the file Sources/.swiftlint.yml:
        """yaml
        opt_in_rules: [custom_rules]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        opt_in_rules: [custom_rules, no_print]
        """
      Then the Config Map shows these settings for Sources:
        | rule         | state                      | detail | set by  |
        | custom_rules | off (no custom rule named) |        | Sources |
        | force_cast   | on (only_rules)            |        | root    |
      And the Config Map shows these settings for Tests:
        | rule         | state           | detail | set by |
        | custom_rules | on (opt-in)     |        | Tests  |
        | force_cast   | on (only_rules) |        | root   |
        | no_print     | on (opt-in)     |        | Tests  |

    Scenario: A file's row in the list counts the custom rules its only_rules turns on
      Given the file .swiftlint.yml:
        """yaml
        only_rules: [force_cast, custom_rules]
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
        """
      Then the Config Map lists these folders:
        | folder | notes        |
        | root   | only 3 rules |

    # SwiftLint adds them to the file's only_rules. The row left them out until issue 269 was fixed.
    Scenario: A file's row in the list counts the analyzer_rules beside its only_rules
      Given the file .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        analyzer_rules: [unused_import]
        """
      Then the Config Map lists these folders:
        | folder | notes        |
        | root   | only 2 rules |
      And the Config Map says about root:
        | notice                                          |
        | Only 2 rules run here — only_rules set by root. |

    Scenario: custom_rules in a folder's only_rules starts none of the custom rules the root defines
      Given the file .swiftlint.yml:
        """yaml
        custom_rules:
          no_print:
            regex: 'print\('
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        only_rules: [force_cast, custom_rules]
        """
      Then the Config Map shows these settings for Tests:
        | rule         | state                      | detail | set by |
        | custom_rules | off (no custom rule named) |        | Tests  |
        | force_cast   | on (only_rules)            |        | Tests  |
      And the Config Map says about Tests:
        | notice                                           |
        | Only 1 rule runs here — only_rules set by Tests. |
      And the Config Map lists these folders:
        | folder | notes           |
        | root   | no rule changes |
        | Tests  | only 1 rule     |

    # SwiftLint warns about the settings, then goes on as though the file didn't define the rule (issue 267).
    Scenario Outline: A custom rule whose settings SwiftLint can't use shows as off, and isn't counted
      Given the file .swiftlint.yml:
        """yaml
        only_rules: [force_cast, custom_rules]
        custom_rules:
          no_dump:
            regex: 'dump\('
          no_print:
            regex: 'print\('
            <setting>
        """
      Then the Config Map shows these settings for root:
        | rule         | state                  | detail | set by |
        | custom_rules | on (only_rules)        |        | root   |
        | force_cast   | on (only_rules)        |        | root   |
        | no_dump      | on (only_rules)        |        | root   |
        | no_print     | off (invalid settings) |        | root   |
      And the Config Map says about root:
        | notice                                          |
        | Only 2 rules run here — only_rules set by root. |

      Examples:
        | setting                 |
        | severity: high          |
        | match_kinds: identifer  |
        | capture_group: 1        |
        | included: '*.swift'     |

    Scenario: Without only_rules, disabling custom_rules turns off a custom rule the file turns on
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [custom_rules]
        opt_in_rules: [no_print]
        custom_rules:
          no_print:
            regex: 'print\('
        """
      Then the Config Map shows these settings for root:
        | rule         | state          | detail | set by |
        | custom_rules | off (disabled) |        | root   |
        | no_print     | off (disabled) |        | root   |

  Rule: The files the root names in parent_config and child_config are part of the root

    Scenario: They apply in every folder, the parent first and the child last
      Given the file .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        child_config: strict.yml
        disabled_rules: [todo]
        line_length: 120
        """
      And the file ../Shared/base.yml:
        """yaml
        opt_in_rules: [empty_count]
        line_length: 100
        """
      And the file strict.yml:
        """yaml
        opt_in_rules: [todo]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [empty_count]
        """
      Then the Config Map lists these folders:
        | folder | notes                                                              |
        | root   | -1 disabled, 1 configured, pulls in ../Shared/base.yml, strict.yml |
        | Tests  | -1 disabled                                                        |
      And the layer chain for Tests is "../Shared/base.yml ▸ root ▸ strict.yml ▸ Tests"
      And the Config Map shows these settings for Tests:
        | rule        | state          | detail                       | set by     |
        | empty_count | off (disabled) |                              | Tests      |
        | line_length | configured     | overrides ../Shared/base.yml | root       |
        | todo        | on (opt-in)    |                              | strict.yml |

    Scenario: A folder's own file can be the root's child, and then it doesn't stand in for the root's
      Given the file .swiftlint.yml:
        """yaml
        child_config: Sources/.swiftlint.yml
        disabled_rules: [todo]
        """
      And the file Sources/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      And the file Sources/Legacy/.swiftlint.yml:
        """yaml
        opt_in_rules: [empty_count]
        """
      Then the layer chain for root is "root ▸ Sources"
      And the layer chain for Sources/Legacy is "root ▸ Sources ▸ Legacy"
      And the Config Map has nothing to say about Sources/Legacy

    Scenario: A nested file's parent_config is ignored
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        parent_config: relaxed.yml
        disabled_rules: [force_cast]
        """
      And the file Tests/relaxed.yml:
        """yaml
        disabled_rules: [force_try]
        """
      Then the layer chain for Tests is "root ▸ Tests"
      And the Config Map shows these settings for Tests:
        | rule       | state          | detail | set by |
        | force_cast | off (disabled) |        | Tests  |
        | todo       | off (disabled) |        | root   |

    Scenario: A parent on the web can't be shown until SwiftLint has fetched it
      Given the file .swiftlint.yml:
        """yaml
        parent_config: https://example.com/base.yml
        disabled_rules: [todo]
        """
      Then the layer chain for root is "https://example.com/base.yml ▸ root"
      And the Config Map says about root:
        | notice                                                                                      |
        | https://example.com/base.yml isn't shown: SwiftLint fetches it the next time it lints here. |

    Scenario: A parent on the web that SwiftLint couldn't fetch leaves the root out too
      Given the file .swiftlint.yml:
        """yaml
        parent_config: https://example.com/base.yml
        disabled_rules: [todo]
        """
      When the user analyzes the project, and SwiftLint reports nothing
      Then the layer chain for root is "https://example.com/base.yml (not in effect) ▸ root (not in effect)"
      And the Config Map says about root:
        | notice                                                                                                                                                                                                                         |
        | SwiftLint ignores the root config and every config it pulls in and starts from its defaults. SwiftLint couldn't fetch https://example.com/base.yml when it last linted here, or couldn't save it, and has no copy from before. |

    Scenario: One that SwiftLint can't read leaves the root out too
      Given the file .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        disabled_rules: [todo]
        excluded: [Generated]
        """
      And the file ../Shared/base.yml:
        """yaml
        opt_in_rules: [empty_count
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      Then the Config Map lists these folders:
        | folder | notes                                                   |
        | root   | -1 disabled, not in effect, pulls in ../Shared/base.yml |
        | Tests  | -1 disabled                                             |
      And the layer chain for Tests is "../Shared/base.yml (not in effect) ▸ root (not in effect) ▸ Tests"
      And the Config Map shows these settings for Tests:
        | rule       | state          | detail | set by |
        | force_cast | off (disabled) |        | Tests  |
      And the Config Map says about Tests:
        | notice                                                                                                                            |
        | SwiftLint can't read ../Shared/base.yml, so it ignores the root config and every config it pulls in and starts from its defaults. |

    # SwiftLint takes the root's file for a folder's there, so its rules count and its excluded paths don't (issue 306).
    Scenario: In a temporary folder, SwiftLint still applies the root by itself
      Given the project is in a temporary folder
      And the file .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        disabled_rules: [todo]
        excluded: [Generated]
        """
      And the file ../Shared/base.yml:
        """yaml
        opt_in_rules: [empty_count
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      Then the Config Map lists these folders:
        | folder | notes                                    |
        | root   | -1 disabled, pulls in ../Shared/base.yml |
        | Tests  | -1 disabled                              |
      And the layer chain for root is "../Shared/base.yml (not in effect) ▸ root"
      And the Config Map shows these settings for root:
        | rule | state          | detail | set by |
        | todo | off (disabled) |        | root   |
      And the Config Map says about root:
        | notice |
        | SwiftLint can't read ../Shared/base.yml, so it ignores parent_config and child_config in the root config. The project is under /private, where temporary folders are. There, where SwiftLint can still lint, it goes by the rules and their settings in the project's own .swiftlint.yml, but by nothing else in it, such as excluded and included, and not in a folder that has a .swiftlint.yml of its own. |
      And the layer chain for Tests is "../Shared/base.yml (not in effect) ▸ root (not in effect) ▸ Tests"

    # As in a temporary folder (issue 349).
    Scenario: In a project opened through a symlink, SwiftLint still applies the root by itself
      Given the project is opened through a symlink
      And the file .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        disabled_rules: [todo]
        """
      And the file ../Shared/base.yml:
        """yaml
        opt_in_rules: [empty_count
        """
      Then the layer chain for root is "../Shared/base.yml (not in effect) ▸ root"
      And the Config Map shows these settings for root:
        | rule | state          | detail | set by |
        | todo | off (disabled) |        | root   |
      And the Config Map says about root:
        | notice |
        | SwiftLint can't read ../Shared/base.yml, so it ignores parent_config and child_config in the root config. The project was opened by a path that isn't its real one, such as through a symlink. That way, where SwiftLint can still lint, it goes by the rules and their settings in the project's own .swiftlint.yml, but by nothing else in it, such as excluded and included, and not in a folder that has a .swiftlint.yml of its own. |

    Scenario Outline: SwiftLint refuses them all when <reason>, and the root with them
      Given the file .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        disabled_rules: [todo]
        """
      And the file ../Shared/base.yml:
        """yaml
        opt_in_rules: [empty_count]
        <line>
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      Then the layer chain for Tests is "../Shared/base.yml (not in effect) ▸ root (not in effect) ▸ Tests"
      And the Config Map shows these settings for Tests:
        | rule       | state          | detail | set by |
        | force_cast | off (disabled) |        | Tests  |
      And the Config Map says about Tests:
        | notice                                                                                                |
        | SwiftLint ignores the root config and every config it pulls in and starts from its defaults. <notice> |

      Examples:
        | reason                        | line                     | notice                                                                                                                                                          |
        | a parent names a second child | child_config: strict.yml | ../Shared/base.yml has more than one child, .swiftlint.yml and ../Shared/strict.yml, counting each config that names it in parent_config. SwiftLint allows one. |
        | a parent's lists clash        | only_rules: [todo]       | ../Shared/base.yml has only_rules together with opt_in_rules or disabled_rules.                                                                                 |

    Scenario: It refuses them when they name each other in a circle, too
      Given the file .swiftlint.yml:
        """yaml
        child_config: strict.yml
        disabled_rules: [todo]
        """
      And the file strict.yml:
        """yaml
        child_config: .swiftlint.yml
        """
      Then the Config Map lists these folders:
        | folder | notes                                           |
        | root   | -1 disabled, not in effect, pulls in strict.yml |
      And the Config Map says about root:
        | notice                                                                                                                                                                                          |
        | SwiftLint ignores the root config and every config it pulls in and starts from its defaults. .swiftlint.yml and strict.yml pull each other in, in a circle, with parent_config or child_config. |

  Rule: included, excluded and reporter come from the root alone

    Scenario: A nested file's paths have no effect, and its folder says so
      Given the file .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        excluded: [Generated]
        """
      And the file ../Shared/base.yml:
        """yaml
        excluded: [Vendor]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        excluded: [Fixtures]
        """
      And the file Tools/.swiftlint.yml:
        """yaml
        included: [Scripts]
        """
      Then the Config Map lists these folders:
        | folder | notes                                    |
        | root   | config only, pulls in ../Shared/base.yml |
        | Tests  | config only, ineffective exclusions      |
        | Tools  | config only, ineffective exclusions      |
      And the Config Map says about Tests:
        | notice                                                            |
        | excluded: ../Shared/Vendor (../Shared/base.yml); Generated (root) |

    Scenario: ${PWD} is the project's folder, whichever file names it
      Given the file .swiftlint.yml:
        """yaml
        parent_config: ../Shared/base.yml
        """
      And the file ../Shared/base.yml:
        """yaml
        excluded: ["${PWD}/Generated", Vendor]
        """
      Then the Config Map says about root:
        | notice                                                     |
        | excluded (../Shared/base.yml): Generated, ../Shared/Vendor |

    # Should the folder say so, as it does for paths? SwiftLint ignores a nested reporter in the same way.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/153
    @undecided
    Scenario: Nothing says that a nested file's reporter has no effect
      Given the file .swiftlint.yml:
        """yaml
        reporter: json
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        reporter: xcode
        """
      Then the Config Map lists these folders:
        | folder | notes       |
        | root   | config only |
        | Tests  | config only |
      And the Config Map has nothing to say about Tests

  Rule: A file that can't be read still counts as the nearest

    # SwiftLint doesn't get as far as linting the folder: it stops with an error that names the mistake in the YAML.
    Scenario: The files above it stay skipped, and it sets nothing
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file Sources/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      And the file Sources/Legacy/.swiftlint.yml:
        """yaml
        disabled_rules: [force_try
        """
      Then the Config Map lists these folders:
        | folder  | notes                         |
        | root    | -1 disabled                   |
        | Sources | -1 disabled                   |
        | Legacy  | parse error, replaces Sources |
      And the layer chain for Sources/Legacy is "root ▸ Legacy"
      And the Config Map shows these settings for Sources/Legacy:
        | rule | state          | detail | set by |
        | todo | off (disabled) |        | root   |

  Rule: A file with nothing in it can be read, and changes nothing

    Scenario: A file with nothing but comments
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file Sources/.swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      And the file Sources/Legacy/.swiftlint.yml:
        """yaml
        # Nothing here yet
        """
      Then the Config Map lists these folders:
        | folder  | notes                             |
        | root    | -1 disabled                       |
        | Sources | -1 disabled                       |
        | Legacy  | no rule changes, replaces Sources |
      And the Config Map shows these settings for Sources/Legacy:
        | rule | state          | detail | set by |
        | todo | off (disabled) |        | root   |

    Scenario: A file with only the line that starts a YAML document
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        ---
        """
      Then the Config Map lists these folders:
        | folder | notes           |
        | root   | -1 disabled     |
        | Tests  | no rule changes |

  Rule: A setting counts however the file writes it

    Scenario: A severity on its own is a setting like any other
      Given the file .swiftlint.yml:
        """yaml
        force_cast: error
        force_try:
          severity: error
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        force_cast: warning
        """
      Then the Config Map lists these folders:
        | folder | notes        |
        | root   | 2 configured |
        | Tests  | 1 configured |
      And the Config Map shows these settings for Tests:
        | rule       | state   | detail         | set by |
        | force_cast | warning | overrides root | Tests  |
        | force_try  | error   |                | root   |

    Scenario: So is a list of levels
      Given the file .swiftlint.yml:
        """yaml
        line_length: 120
        type_body_length: [300, 400]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        line_length: [150, 200]
        """
      Then the Config Map lists these folders:
        | folder | notes        |
        | root   | 2 configured |
        | Tests  | 1 configured |
      And the Config Map shows these settings for Tests:
        | rule             | state      | detail         | set by |
        | line_length      | configured | overrides root | Tests  |
        | type_body_length | configured |                | root   |

  Rule: What some lines do depends on the kind of a rule

    Scenario: "all" is every rule of the list's kind, not a rule
      Given SwiftLint has these rules:
        | rule          | kind     |
        | empty_count   | opt-in   |
        | explicit_init | opt-in   |
        | force_cast    | standard |
        | unused_import | analyzer |
      And the file .swiftlint.yml:
        """yaml
        disabled_rules: [empty_count, force_cast, unused_import]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        opt_in_rules: [all]
        """
      And the file Tools/.swiftlint.yml:
        """yaml
        analyzer_rules: [all]
        """
      Then the Config Map lists these folders:
        | folder | notes        |
        | root   | -3 disabled  |
        | Tests  | +all opt-in  |
        | Tools  | all analyzer |
      And the Config Map shows these settings for Tests:
        | rule          | state          | detail | set by |
        | empty_count   | on (opt-in)    |        | Tests  |
        | explicit_init | on (opt-in)    |        | Tests  |
        | force_cast    | off (disabled) |        | root   |
        | unused_import | off (disabled) |        | root   |
      And the Config Map shows these settings for Tools:
        | rule          | state          | detail | set by |
        | empty_count   | off (disabled) |        | root   |
        | force_cast    | off (disabled) |        | root   |
        | unused_import | analyzer       |        | Tools  |

    Scenario: It adds every one of them to the root's only_rules
      Given SwiftLint has these rules:
        | rule          | kind     |
        | empty_count   | opt-in   |
        | explicit_init | opt-in   |
        | force_cast    | standard |
        | todo          | standard |
      And the file .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        empty_count: error
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        opt_in_rules: [all]
        """
      Then the Config Map shows these settings for root:
        | rule        | state                   | detail | set by |
        | empty_count | off (not in only_rules) |        | root   |
        | force_cast  | on (only_rules)         |        | root   |
      And the Config Map shows these settings for Tests:
        | rule          | state           | detail | set by |
        | empty_count   | on (opt-in)     |        | Tests  |
        | explicit_init | on (opt-in)     |        | Tests  |
        | force_cast    | on (only_rules) |        | root   |
      And the Config Map says about Tests:
        | notice                                          |
        | Only 3 rules run here — only_rules set by root. |

    Scenario: A setting doesn't turn on a rule that has to be opted in
      Given SwiftLint has these rules:
        | rule          | kind     |
        | empty_count   | opt-in   |
        | force_cast    | standard |
        | unused_import | analyzer |
      And the file .swiftlint.yml:
        """yaml
        empty_count: error
        force_cast: warning
        unused_import:
          severity: error
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        opt_in_rules: [empty_count]
        """
      Then the Config Map shows these settings for root:
        | rule          | state              | detail | set by |
        | empty_count   | off (not opted in) |        | root   |
        | force_cast    | warning            |        | root   |
        | unused_import | off (not opted in) |        | root   |
      And the Config Map shows these settings for Tests:
        | rule          | state              | detail | set by |
        | empty_count   | on (opt-in)        |        | Tests  |
        | force_cast    | warning            |        | root   |
        | unused_import | off (not opted in) |        | root   |

  Rule: The Config Map leaves some things out

    # Should the folder say so? SwiftLint stops with an error as soon as it needs this file, and lints nothing. For the
    # project's own file the app shows a warning above every section.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/153
    @undecided
    Scenario: Nothing says that a nested file's lists clash
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        only_rules: [force_cast, force_try]
        opt_in_rules: [empty_count]
        """
      Then the Config Map lists these folders:
        | folder | notes        |
        | root   | -1 disabled  |
        | Tests  | only 2 rules |
      And the Config Map says about Tests:
        | notice                                           |
        | Only 2 rules run here — only_rules set by Tests. |
