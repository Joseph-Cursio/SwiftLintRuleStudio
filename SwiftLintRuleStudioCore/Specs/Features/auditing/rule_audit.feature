Feature: What Rule Audit says turning a rule on would cost
  Rule Audit tries each rule that is off, one at a time, in a copy of the project, and counts the violations SwiftLint
  finds there. A rule with none is safe to enable, and Enable All Safe Rules picks just those. So a count that leaves
  something out does harm: it calls a rule safe that isn't.

  Impact Simulation counts the same way, for one rule.

  Background:
    Given SwiftLint has these rules:
      | rule          | kind     |
      | force_cast    | standard |
      | todo          | standard |
      | empty_count   | opt-in   |
      | unused_import | analyzer |

  Rule: Each rule that is off is counted, and it is safe only with a count of none

    Scenario: The rules that are off are counted, and those that are on aren't
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      And the project's Swift files break these rules:
        | file            | breaks                       |
        | Sources/A.swift | force_cast, force_cast, todo |
        | Sources/B.swift | force_cast                   |
      Then Rule Audit shows:
        | rule          | violations    | files                            | safe |
        | force_cast    | 3             | Sources/A.swift, Sources/B.swift | no   |
        | empty_count   | 0             |                                  | yes  |
        | unused_import | Can't measure |                                  | no   |

    # SwiftLint runs analyzer rules only when it analyzes a full build, so a count would be none whatever the code
    # holds.
    Scenario: An analyzer rule can't be counted, so it is never called safe
      Given the file .swiftlint.yml:
        """yaml
        opt_in_rules: [empty_count]
        """
      And the project's Swift files break these rules:
        | file            | breaks        |
        | Sources/A.swift | unused_import |
      Then Rule Audit shows:
        | rule          | violations    | files | safe |
        | unused_import | Can't measure |       | no   |

  Rule: Files that turning the rule on wouldn't reach are left out

    Scenario: Excluded files aren't counted
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        opt_in_rules: [empty_count]
        excluded: [Generated]
        """
      And the project's Swift files break these rules:
        | file              | breaks     |
        | Generated/A.swift | force_cast |
        | Sources/B.swift   | force_cast |
      Then Rule Audit shows:
        | rule          | violations    | files           | safe |
        | force_cast    | 1             | Sources/B.swift | no   |
        | unused_import | Can't measure |                 | no   |

    Scenario: A folder whose own file turns the rule off keeps it off
      Given the file .swiftlint.yml:
        """yaml
        opt_in_rules: []
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [empty_count]
        """
      And the project's Swift files break these rules:
        | file          | breaks      |
        | Tests/A.swift | empty_count |
        | Tests/B.swift | empty_count |
      Then Rule Audit shows:
        | rule          | violations    | files | safe |
        | empty_count   | 0             |       | yes  |
        | unused_import | Can't measure |       | no   |

    Scenario: A folder whose own only_rules leaves the rule out keeps it off
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        opt_in_rules: [empty_count]
        """
      And the file Legacy/.swiftlint.yml:
        """yaml
        only_rules: [todo]
        """
      And the project's Swift files break these rules:
        | file            | breaks     |
        | Legacy/A.swift  | force_cast |
        | Sources/B.swift | force_cast |
      Then Rule Audit shows:
        | rule          | violations    | files           | safe |
        | force_cast    | 1             | Sources/B.swift | no   |
        | unused_import | Can't measure |                 | no   |

    # An older version of the app wrote such a block. SwiftLint doesn't know it.
    Scenario: A folder whose own file has only a rules block keeps nothing off
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        opt_in_rules: [empty_count]
        """
      And the file Legacy/.swiftlint.yml:
        """yaml
        rules:
          force_cast: false
        """
      And the project's Swift files break these rules:
        | file           | breaks     |
        | Legacy/A.swift | force_cast |
      Then Rule Audit shows:
        | rule          | violations    | files          | safe |
        | force_cast    | 1             | Legacy/A.swift | no   |
        | unused_import | Can't measure |                | no   |

    # See nested/nearest_config.feature: only the nearest file at or above a folder joins the root's.
    Scenario: The rule comes back below a folder that turns it off, where another file is nearer
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: []
        """
      And the file Tests/.swiftlint.yml:
        """yaml
        disabled_rules: [empty_count]
        """
      And the file Tests/Helpers/.swiftlint.yml:
        """yaml
        disabled_rules: [todo]
        """
      And the project's Swift files break these rules:
        | file                  | breaks      |
        | Tests/A.swift         | empty_count |
        | Tests/Helpers/B.swift | empty_count |
      Then Rule Audit shows:
        | rule          | violations    | files                 | safe |
        | empty_count   | 1             | Tests/Helpers/B.swift | no   |
        | unused_import | Can't measure |                       | no   |

  Rule: Files the .swiftlint.yml pulls in count as they do for SwiftLint

    Scenario: A setting in a pulled-in file applies
      Given the file .swiftlint.yml:
        """yaml
        parent_config: Shared/base.yml
        """
      And the file Shared/base.yml:
        """yaml
        disabled_rules: [force_cast]
        opt_in_rules: [empty_count]
        excluded: [../Generated]
        """
      And the project's Swift files break these rules:
        | file              | breaks     |
        | Generated/A.swift | force_cast |
        | Sources/B.swift   | force_cast |
      Then Rule Audit shows:
        | rule          | violations    | files           | safe |
        | force_cast    | 1             | Sources/B.swift | no   |
        | unused_import | Can't measure |                 | no   |

    Scenario: Files it names that are missing are ignored, and the rest of it applies
      Given the file .swiftlint.yml:
        """yaml
        parent_config: Shared/base.yml
        child_config: Shared/local.yml
        disabled_rules: [force_cast]
        opt_in_rules: [empty_count]
        excluded: [Generated]
        """
      And the project's Swift files break these rules:
        | file              | breaks     |
        | Generated/A.swift | force_cast |
        | Sources/B.swift   | force_cast |
      Then Rule Audit shows:
        | rule          | violations    | files           | safe |
        | force_cast    | 1             | Sources/B.swift | no   |
        | unused_import | Can't measure |                 | no   |

  Rule: Nothing is counted when SwiftLint would ignore the .swiftlint.yml
    SwiftLint then lints with its own defaults, so turning a rule on in the file may change nothing.

    Scenario: Files that pull each other in, in a circle
      Given the file .swiftlint.yml:
        """yaml
        parent_config: Shared/base.yml
        disabled_rules: [force_cast]
        """
      And the file Shared/base.yml:
        """yaml
        parent_config: ../.swiftlint.yml
        """
      And the project's Swift files break these rules:
        | file            | breaks |
        | Sources/A.swift |        |
      Then Rule Audit shows:
        | rule          | violations    | files | safe |
        | force_cast    | Failed        |       | no   |
        | empty_count   | Failed        |       | no   |
        | unused_import | Can't measure |       | no   |
      And Rule Audit says about force_cast:
        """
        SwiftLint rejects this workspace's configuration and falls back to its defaults, so turning a rule on may change
        nothing. .swiftlint.yml and Shared/base.yml pull each other in, in a circle, with `parent_config` or
        `child_config`. Fix that to simulate.
        """

    Scenario: A pulled-in file whose lists clash
      Given the file .swiftlint.yml:
        """yaml
        parent_config: Shared/base.yml
        """
      And the file Shared/base.yml:
        """yaml
        only_rules: [todo]
        disabled_rules: [force_cast]
        """
      And the project's Swift files break these rules:
        | file            | breaks |
        | Sources/A.swift |        |
      Then Rule Audit says about empty_count:
        """
        SwiftLint rejects this workspace's configuration and falls back to its defaults, so turning a rule on may change
        nothing. Shared/base.yml has `only_rules` together with `opt_in_rules` or `disabled_rules`. Fix that to
        simulate.
        """

    Scenario: Settings for one rule under two of its names
      Given the file .swiftlint.yml:
        """yaml
        variable_name: warning
        identifier_name: error
        """
      And the project's Swift files break these rules:
        | file            | breaks |
        | Sources/A.swift |        |
      Then Rule Audit says about empty_count:
        """
        SwiftLint rejects this workspace's configuration and falls back to its defaults, so turning a rule on may change
        nothing. .swiftlint.yml has settings for `identifier_name` under more than one of its names. Fix that to
        simulate.
        """

    Scenario: A file that isn't valid YAML
      Given the file .swiftlint.yml:
        """yaml
        opt_in_rules: [todo
        """
      And the project's Swift files break these rules:
        | file            | breaks |
        | Sources/A.swift |        |
      Then Rule Audit says about empty_count:
        """
        SwiftLint rejects this workspace's configuration and falls back to its defaults, so turning a rule on may change
        nothing. .swiftlint.yml can't be opened, or isn't valid YAML. Fix that to simulate.
        """

  Rule: A .swiftlint.yml whose own lists clash is counted as the app would repair it
    SwiftLint ignores this file too, but the app offers to repair it (see rules/only_rules_repair.feature), so the count
    is what the repaired file would give. It can't repair a file this one pulls in. Until the repair, it turns no rule
    on here, unless that settles the clash (see rules/toggling_rules.feature).

    Scenario: The rules the repaired file leaves off are counted
      Given the file .swiftlint.yml:
        """yaml
        only_rules: [todo]
        disabled_rules: [force_cast]
        """
      And the project's Swift files break these rules:
        | file            | breaks                  |
        | Sources/A.swift | force_cast, empty_count |
      Then Rule Audit shows:
        | rule          | violations    | files           | safe |
        | force_cast    | 1             | Sources/A.swift | no   |
        | empty_count   | 1             | Sources/A.swift | no   |
        | unused_import | Can't measure |                 | no   |

  Rule: A folder's file that SwiftLint can't use stops the audit only where SwiftLint needs it

    Scenario: A folder's file whose lists clash is named
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      And the file Vendor/.swiftlint.yml:
        """yaml
        only_rules: [todo]
        disabled_rules: [force_cast]
        """
      And the project's Swift files break these rules:
        | file            | breaks |
        | Sources/A.swift |        |
        | Vendor/B.swift  |        |
      Then Rule Audit shows:
        | rule          | violations    | files | safe |
        | force_cast    | Failed        |       | no   |
        | empty_count   | Failed        |       | no   |
        | unused_import | Can't measure |       | no   |
      And Rule Audit says about force_cast:
        """
        SwiftLint stops with an error on Vendor/.swiftlint.yml, so there is nothing to simulate. It has `only_rules`
        together with `opt_in_rules` or `disabled_rules`. Fix that to simulate.
        """

    Scenario: A folder's file that isn't valid YAML is named
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      And the file Vendor/.swiftlint.yml:
        """yaml
        disabled_rules: [todo
        """
      And the project's Swift files break these rules:
        | file           | breaks |
        | Vendor/A.swift |        |
      Then Rule Audit says about force_cast:
        """
        SwiftLint stops with an error on Vendor/.swiftlint.yml, so there is nothing to simulate. It isn't valid YAML.
        Fix that to simulate.
        """

    Scenario: A folder's file with settings for one rule under two of its names is named
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        """
      And the file Vendor/.swiftlint.yml:
        """yaml
        variable_name: warning
        identifier_name: error
        """
      And the project's Swift files break these rules:
        | file           | breaks |
        | Vendor/A.swift |        |
      Then Rule Audit says about force_cast:
        """
        SwiftLint stops with an error on Vendor/.swiftlint.yml, so there is nothing to simulate. It has settings for
        `identifier_name` under more than one of the rule's names. Fix that to simulate.
        """

    Scenario Outline: One in <where> does no harm
      Given the file .swiftlint.yml:
        """yaml
        disabled_rules: [force_cast]
        opt_in_rules: [empty_count]
        excluded: [Vendor]
        """
      And the file <folder>/.swiftlint.yml:
        """yaml
        only_rules: [todo]
        disabled_rules: [force_cast]
        """
      And the project's Swift files break these rules:
        | file            | breaks     |
        | Sources/A.swift | force_cast |
        | Vendor/B.swift  | force_cast |
      Then Rule Audit shows:
        | rule          | violations    | files           | safe |
        | force_cast    | 1             | Sources/A.swift | no   |
        | unused_import | Can't measure |                 | no   |

      Examples:
        | folder | where                        |
        | Vendor | an excluded folder           |
        | Docs   | a folder with no Swift files |
