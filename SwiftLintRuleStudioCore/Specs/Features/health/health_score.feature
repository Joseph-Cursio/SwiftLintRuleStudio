Feature: What moves a config's health score, and what the app recommends to raise it
  The Dashboard gives the .swiftlint.yml a Health Score from 0 to 100, with a grade. The score is made of five parts,
  and the app recommends what to do about the low ones.

  These scenarios show what moves the score, and which way, not by how much. Each change lists every part that moves, so
  a part that isn't listed stayed as it was.

  Background:
    Given SwiftLint has these rules:
      | rule              | kind     | category    |
      | force_cast        | standard | idiomatic   |
      | identifier_name   | standard | style       |
      | line_length       | standard | metrics     |
      | todo              | standard | lint        |
      | type_name         | standard | idiomatic   |
      | attributes        | opt-in   | style       |
      | closure_spacing   | opt-in   | style       |
      | empty_count       | opt-in   | performance |
      | empty_string      | opt-in   | performance |
      | explicit_init     | opt-in   | idiomatic   |
      | first_where       | opt-in   | performance |
      | last_where        | opt-in   | performance |
      | modifier_order    | opt-in   | style       |
      | reduce_into       | opt-in   | performance |
      | sorted_first_last | opt-in   | performance |
      | unused_import     | analyzer | lint        |

  Rule: Each score has one grade

    Scenario: The grades
      Then health scores are graded:
        | from | to  | grade | name       |
        | 90   | 100 | A     | Excellent  |
        | 75   | 89  | B     | Good       |
        | 60   | 74  | C     | Fair       |
        | 40   | 59  | D     | Needs Work |
        | 0    | 39  | F     | Poor       |

  Rule: Rules Coverage is how many of SwiftLint's rules run, up to half of them

    Scenario: Fewer rules lower it, and more raise it
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      When the user turns off the standard rule force_cast
      Then the health score changes:
        | part           | change |
        | Health Score   | down   |
        | Rules Coverage | down   |
      When the user turns on the opt-in rule attributes
      Then the health score changes:
        | part           | change |
        | Health Score   | up     |
        | Rules Coverage | up     |

    # 13 of the 16 rules run, then 14, then 15. The reference guide says that going above half moves the score down.
    # Should it, or is the guide wrong?
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/155
    @undecided
    Scenario: Past half of the rules, more change nothing
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
          - empty_string
          - explicit_init
          - first_where
          - last_where
          - modifier_order
          - reduce_into
          - sorted_first_last
        """
      When the user turns on the opt-in rule attributes
      Then the health score doesn't change
      When the user turns on the opt-in rule closure_spacing
      Then the health score doesn't change

  Rule: Category Balance is how many of the five categories have a rule that runs

    # The same number of rules run before and after. todo is the only rule of its category, lint, that runs.
    Scenario: A category with no rule left lowers it
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - force_cast
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules:
          - todo
        """
      Then the health score changes:
        | part             | change |
        | Health Score     | down   |
        | Category Balance | down   |

  Rule: Opt-In Adoption is how many of 12 opt-in rules, chosen by the app, run

    # explicit_init is one of the 12, and attributes isn't.
    Scenario: One of the 12 raises it, and another opt-in rule doesn't
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - attributes
        """
      When the .swiftlint.yml becomes:
        """yaml
        opt_in_rules:
          - explicit_init
        """
      Then the health score changes:
        | part            | change |
        | Health Score    | up     |
        | Opt-In Adoption | up     |

    Scenario: One of the 12 that is listed but turned off by its settings doesn't count
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - attributes
        """
      When the .swiftlint.yml becomes:
        """yaml
        opt_in_rules:
          - attributes
          - explicit_init
        explicit_init:
          enabled: false
        """
      Then the health score doesn't change

  Rule: No Deprecated Rules falls with each rule name in the file that SwiftLint has renamed, deprecated or removed

    Scenario: A renamed rule counts under its old name, and not under its current one
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - variable_name
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules:
          - identifier_name
        """
      Then the health score changes:
        | part                | change |
        | Health Score        | up     |
        | No Deprecated Rules | up     |

    Scenario Outline: <rule>, which SwiftLint <what>, lowers it
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      When the .swiftlint.yml becomes:
        """yaml
        line_length: 120
        <rule>: error
        """
      Then the health score changes:
        | part                | change |
        | Health Score        | down   |
        | No Deprecated Rules | down   |

      Examples:
        | rule               | what                     |
        | variable_name      | renamed                  |
        | anyobject_protocol | deprecated, then removed |
        | tuple_pattern      | removed                  |

    Scenario: Each one lowers it further
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - anyobject_protocol
        """
      When the .swiftlint.yml becomes:
        """yaml
        disabled_rules:
          - anyobject_protocol
          - tuple_pattern
        """
      Then the health score changes:
        | part                | change |
        | Health Score        | down   |
        | No Deprecated Rules | down   |

  Rule: A name doesn't count while the SwiftLint installed still has a rule by that name

    Scenario: A SwiftLint from before the rename
      Given SwiftLint has these rules:
        | rule          | kind     | category |
        | variable_name | standard | style    |
        | line_length   | standard | metrics  |
      And the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      When the .swiftlint.yml becomes:
        """yaml
        line_length: 120
        variable_name: error
        """
      Then the health score doesn't change

  Rule: Path Configuration is whether the file says which folders to check

    Scenario: Excluded paths raise it, a common one such as Pods raises it again, and so do included paths
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      When the .swiftlint.yml becomes:
        """yaml
        line_length: 120
        excluded:
          - Generated
        """
      Then the health score changes:
        | part               | change |
        | Health Score       | up     |
        | Path Configuration | up     |
      When the .swiftlint.yml becomes:
        """yaml
        line_length: 120
        excluded:
          - Generated
          - Pods
        """
      Then the health score changes:
        | part               | change |
        | Health Score       | up     |
        | Path Configuration | up     |
      When the .swiftlint.yml becomes:
        """yaml
        line_length: 120
        excluded:
          - Generated
          - Pods
        included:
          - Sources
        """
      Then the health score changes:
        | part               | change |
        | Health Score       | up     |
        | Path Configuration | up     |

    Scenario: A second path of the same sort changes nothing
      Given the .swiftlint.yml:
        """yaml
        excluded:
          - Pods
        """
      When the .swiftlint.yml becomes:
        """yaml
        excluded:
          - Pods
          - Carthage
        """
      Then the health score doesn't change

  Rule: The app recommends something for each part that is low, the most urgent first

    Scenario: SwiftLint's own choice of rules, with no paths excluded
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      Then the app recommends:
        | priority | title                           |
        | High     | Configure Excluded Paths        |
        | Medium   | Enable Recommended Opt-In Rules |

    Scenario: The opt-in advice names three of the 12 that don't run, in alphabetical order
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
          - explicit_init
        """
      Then the recommendation "Enable Recommended Opt-In Rules" says "Consider enabling: contains_over_first_not_nil, empty_string, first_where"

    Scenario: Hardly any rules
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - todo
        """
      Then the app recommends:
        | priority | title                           |
        | High     | Configure Excluded Paths        |
        | High     | Enable More Rules               |
        | Medium   | Enable Recommended Opt-In Rules |
        | Low      | Improve Category Coverage       |

    Scenario: Half of the 12 opt-in rules, four categories and an excluded path are enough
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - todo
          - empty_count
          - explicit_init
          - first_where
          - last_where
          - modifier_order
          - reduce_into
        excluded:
          - Generated
        """
      Then the app recommends nothing

    # One rule more than above makes 8 of the 16. Rules Coverage gives that full marks, and the app recommends fewer
    # rules from about 45% on. Should it wait until more than half of them run?
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/155
    @undecided
    Scenario: Half of the rules get full marks, and advice to have fewer
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - todo
          - empty_count
          - explicit_init
          - first_where
          - last_where
          - modifier_order
          - reduce_into
        excluded:
          - Generated
        """
      When the user turns on the standard rule line_length
      Then the health score changes:
        | part             | change |
        | Health Score     | up     |
        | Rules Coverage   | up     |
        | Category Balance | up     |
      And the app recommends:
        | priority | title                   |
        | Low      | Consider Reducing Rules |
