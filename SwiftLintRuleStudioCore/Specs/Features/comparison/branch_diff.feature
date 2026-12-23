Feature: Comparing the project's .swiftlint.yml with the one on another git branch or tag

  Branch Diff answers what would change if the project had the .swiftlint.yml of another branch. It finds the same
  differences as Compare Configs, which change_summary.feature describes, and calls the project's own file Current.

  Background:
    Given SwiftLint has these rules:
      | rule            | kind     |
      | force_cast      | standard |
      | identifier_name | standard |
      | line_length     | standard |
      | todo            | standard |
      | empty_count     | opt-in   |

  Rule: Branch Diff offers every other local branch, and every tag

    Scenario: The current branch is shown, not offered
      Given the project is a git repository, on the branch main
      And the branch release has this .swiftlint.yml:
        """yaml
        line_length: 120
        """
      And the branch feature/lint has this .swiftlint.yml:
        """yaml
        line_length: 140
        """
      And the tag 1.0 has this .swiftlint.yml:
        """yaml
        line_length: 100
        """
      Then Branch Diff shows main as the current branch
      And Branch Diff offers:
        | section  | name         |
        | Branches | feature/lint |
        | Branches | release      |
        | Tags     | 1.0          |

    Scenario: With a tag checked out, no branch is current, and every one is offered
      Given the project is a git repository, on the branch main
      And the tag 1.0 has this .swiftlint.yml:
        """yaml
        line_length: 100
        """
      And the tag 1.0 is checked out
      Then Branch Diff says no branch is checked out
      And Branch Diff offers:
        | section  | name |
        | Branches | main |
        | Tags     | 1.0  |

    Scenario: A project outside git has nothing to compare with
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      Then Branch Diff says the project is not in a git repository

  Rule: The project's file as it is now is compared with the file committed to the branch

    Scenario: Each difference says which side has what
      Given the project is a git repository, on the branch main
      And the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - empty_count
        line_length: 120
        excluded:
          - Pods
        """
      And the branch release has this .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        line_length:
          warning: 160
          ignores_urls: true
        force_cast: warning
        included:
          - Sources
        reporter: json
        """
      Then Branch Diff with release shows:
        | section                            | rule        | line                                                  |
        | Runs Only on the Current Branch    | empty_count |                                                       |
        | Runs Only on the Current Branch    | todo        |                                                       |
        | Different Settings                 | force_cast  | severity: Current default, release warning            |
        | Different Settings                 | line_length | ignores_urls: only release sets it (true)             |
        | Different Settings                 | line_length | warning: Current 120, release 160                     |
        | Paths                              |             | Excluded only in Current: Pods                        |
        | Paths                              |             | release lints only Sources; Current lints every path  |
        | Other Settings (Current → release) |             | reporter: default → json                              |

    Scenario: A change that isn't committed yet counts
      Given the project is a git repository, on the branch main
      And the branch main has this .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      And the branch release has this .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - force_cast
        """
      Then Branch Diff with release shows:
        | section                         | rule       | line |
        | Runs Only on the Current Branch | todo       |      |
        | Runs Only on release            | force_cast |      |

    Scenario: A tag is compared as a branch is
      Given the project is a git repository, on the branch main
      And the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      And the tag 1.0 has this .swiftlint.yml:
        """yaml
        only_rules:
          - line_length
        line_length: 120
        """
      Then Branch Diff with 1.0 shows:
        | section                         | rule            | line                                               |
        | Runs Only on the Current Branch | force_cast      |                                                    |
        | Runs Only on the Current Branch | identifier_name |                                                    |
        | Runs Only on the Current Branch | todo            |                                                    |
        | Other Settings (Current → 1.0)  |                 | only_rules added: only the 1 rule it lists run now |

    Scenario: Files that only differ in how they are written show no differences
      Given the project is a git repository, on the branch main
      And the .swiftlint.yml:
        """yaml
        # Agreed by the team.
        disabled_rules: [todo]
        """
      And the branch release has this .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      Then Branch Diff with release shows no differences

  Rule: A branch needs a .swiftlint.yml, and the project doesn't

    Scenario: A branch without the file can't be compared
      Given the project is a git repository, on the branch main
      And the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      And the branch release has this README.md:
        """
        No SwiftLint yet.
        """
      Then Branch Diff can't compare with release: "No .swiftlint.yml found on branch 'release'."

    Scenario: A project without the file is compared as SwiftLint's default rules
      Given the project is a git repository, on the branch main
      And the project has no .swiftlint.yml
      And the branch release has this .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        opt_in_rules:
          - empty_count
        """
      Then Branch Diff with release shows:
        | section                         | rule        | line |
        | Runs Only on the Current Branch | todo        |      |
        | Runs Only on release            | empty_count |      |

  Rule: The branch's file is the one in the project's folder, with the files it pulls in

    Scenario: A project in a folder of the repository has a file of its own there
      Given the project is a folder in a git repository, on the branch main
      And the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      And the branch release has this .swiftlint.yml:
        """yaml
        disabled_rules:
          - force_cast
        """
      And the branch release has this ../.swiftlint.yml:
        """yaml
        disabled_rules:
          - line_length
        """
      Then Branch Diff with release shows:
        | section                         | rule       | line |
        | Runs Only on the Current Branch | force_cast |      |
        | Runs Only on release            | todo       |      |

    Scenario: A parent_config that both have counts for both
      Given the project is a git repository, on the branch main
      And the file team.yml:
        """yaml
        disabled_rules:
          - todo
          - force_cast
        """
      And the branch release has this team.yml:
        """yaml
        disabled_rules:
          - todo
          - force_cast
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      And the branch release has this .swiftlint.yml:
        """yaml
        parent_config: team.yml
        opt_in_rules:
          - todo
        """
      Then Branch Diff with release shows:
        | section              | rule | line |
        | Runs Only on release | todo |      |

    Scenario: A parent_config that the branch has changed counts as the branch has it
      Given the project is a git repository, on the branch main
      And the file team.yml:
        """yaml
        disabled_rules:
          - todo
        """
      And the branch release has this team.yml:
        """yaml
        disabled_rules:
          - force_cast
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      And the branch release has this .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      Then Branch Diff with release shows:
        | section                         | rule       | line |
        | Runs Only on the Current Branch | force_cast |      |
        | Runs Only on release            | todo       |      |

    Scenario: A rule's settings can come from a parent_config
      Given the project is a git repository, on the branch main
      And the file team.yml:
        """yaml
        line_length: 160
        """
      And the branch release has this team.yml:
        """yaml
        line_length: 160
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        line_length: 120
        """
      And the branch release has this .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      Then Branch Diff with release shows:
        | section            | rule        | line                              |
        | Different Settings | line_length | warning: Current 120, release 160 |

    Scenario: Paths and other options can come from a parent_config
      Given the project is a git repository, on the branch main
      And the file team.yml:
        """yaml
        reporter: json
        excluded:
          - Pods
        """
      And the branch release has this team.yml:
        """yaml
        warning_threshold: 10
        excluded:
          - Pods
          - Generated
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      And the branch release has this .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      Then Branch Diff with release shows:
        | section                            | rule | line                                |
        | Paths                              |      | Excluded only in release: Generated |
        | Other Settings (Current → release) |      | reporter: json → default            |
        | Other Settings (Current → release) |      | warning_threshold added             |

    Scenario: A file git doesn't track is there on every branch
      Given the project is a git repository, on the branch main
      And the file team.yml:
        """yaml
        line_length: 160
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        line_length: 120
        """
      And the branch release has this .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      Then Branch Diff with release shows:
        | section            | rule        | line                              |
        | Different Settings | line_length | warning: Current 120, release 160 |

    Scenario: A .swiftlint.yml that is a link stands for the file it leads to
      Given the project is a git repository, on the branch main
      And the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      And the branch release has .swiftlint.yml as a link to Config/lint.yml
      And the branch release has this Config/lint.yml:
        """yaml
        line_length: 160
        """
      Then Branch Diff with release shows:
        | section            | rule        | line                              |
        | Different Settings | line_length | warning: Current 120, release 160 |
