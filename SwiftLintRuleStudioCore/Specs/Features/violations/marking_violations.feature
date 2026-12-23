Feature: Which violations the app lists, and what becomes of the marks the user puts on them
  Violations lists what SwiftLint reported the last time the app analyzed the project. The user can mark a violation as
  suppressed, with a reason, or as resolved. The app keeps both marks to itself: the source doesn't change, so SwiftLint
  goes on reporting the violation, and each analysis has to find out which marks belong to what it reports.

  A place is a file, a line and, where it matters, a column: Sources/A.swift:12:17.

  Rule: Violations lists what the last analysis reported

    Scenario: Each analysis takes the place of the one before
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | severity |
        | force_cast | Sources/A.swift:12 | error    |
        | todo       | Sources/B.swift:3  | warning  |
      When the user analyzes the project, and SwiftLint reports:
        | rule        | at                 | severity |
        | todo        | Sources/B.swift:3  | warning  |
        | empty_count | Sources/C.swift:40 | warning  |
      Then Violations lists:
        | rule        | at                 | mark | severity |
        | todo        | Sources/B.swift:3  |      | warning  |
        | empty_count | Sources/C.swift:40 |      | warning  |
      And the Dashboard shows 0 for Errors and 2 for Warnings

    Scenario: An analysis that fails leaves the list and its marks as they were
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
        | todo       | Sources/B.swift:3  |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint fails
      Then Violations lists:
        | rule       | at                 | mark                                |
        | force_cast | Sources/A.swift:12 | Suppressed: Objective-C returns Any |
        | todo       | Sources/B.swift:3  |                                     |

    # `included` can name a folder outside the project. The project's own folder is called Project here, so the name of
    # the folder in the second row starts with it.
    Scenario: A file outside the project keeps its own path
      When the user analyzes the project, and SwiftLint reports:
        | rule | at                         |
        | todo | ../Shared/A.swift:3        |
        | todo | ../ProjectShared/A.swift:3 |
        | todo | Shared/A.swift:3           |
      Then Violations lists:
        | rule | at                         | mark |
        | todo | ../ProjectShared/A.swift:3 |      |
        | todo | ../Shared/A.swift:3        |      |
        | todo | Shared/A.swift:3           |      |

  Rule: A violation keeps its mark for as long as SwiftLint reports it

    Scenario: Marks outlast an analysis, and the app itself
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
        | todo       | Sources/B.swift:3  |
        | todo       | Sources/B.swift:9  |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      And the user marks todo at Sources/B.swift:3 as resolved
      When the user quits the app and opens the project again
      And the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
        | todo       | Sources/B.swift:3  |
        | todo       | Sources/B.swift:9  |
      Then Violations lists:
        | rule       | at                 | mark                                |
        | force_cast | Sources/A.swift:12 | Suppressed: Objective-C returns Any |
        | todo       | Sources/B.swift:3  | Resolved                            |
        | todo       | Sources/B.swift:9  |                                     |

    # Setting the rule's severity in the .swiftlint.yml does the first, and an edit earlier in the line the second.
    Scenario: It is the same violation with another severity or in another column
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                    | severity |
        | force_cast | Sources/A.swift:12:17 | error    |
        | todo       | Sources/B.swift:3:8   | warning  |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      And the user marks todo at Sources/B.swift:3 as resolved
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                    | severity |
        | force_cast | Sources/A.swift:12:17 | warning  |
        | todo       | Sources/B.swift:3:12  | warning  |
      Then Violations lists:
        | rule       | at                    | mark                                | severity |
        | force_cast | Sources/A.swift:12:17 | Suppressed: Objective-C returns Any | warning  |
        | todo       | Sources/B.swift:3:12  | Resolved                            | warning  |

    Scenario: Two violations of a rule in one line each keep their own mark
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                    |
        | force_cast | Sources/A.swift:12:17 |
        | force_cast | Sources/A.swift:12:42 |
      And the user suppresses force_cast at Sources/A.swift:12:42, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                    |
        | force_cast | Sources/A.swift:12:17 |
        | force_cast | Sources/A.swift:12:42 |
      Then Violations lists:
        | rule       | at                    | mark                                |
        | force_cast | Sources/A.swift:12:17 |                                     |
        | force_cast | Sources/A.swift:12:42 | Suppressed: Objective-C returns Any |

    Scenario: A second violation in a line with a suppressed one isn't suppressed
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                    |
        | force_cast | Sources/A.swift:12:17 |
      And the user suppresses force_cast at Sources/A.swift:12:17, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                    |
        | force_cast | Sources/A.swift:12:17 |
        | force_cast | Sources/A.swift:12:42 |
      Then Violations lists:
        | rule       | at                    | mark                                |
        | force_cast | Sources/A.swift:12:17 | Suppressed: Objective-C returns Any |
        | force_cast | Sources/A.swift:12:42 |                                     |

    # The toolbar's Suppress Selected takes everything that is selected, and asks for no reason.
    Scenario: A violation that is suppressed again keeps its first reason
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user suppresses force_cast at Sources/A.swift:12, since "Suppressed via Violation Inspector"
      Then Violations lists:
        | rule       | at                 | mark                                |
        | force_cast | Sources/A.swift:12 | Suppressed: Objective-C returns Any |

    # Sorting by Date goes by this, and so does an export.
    Scenario: A violation keeps the time it was first found
      Given it is 09:00:00
      And the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
      When it is 10:00:00
      And the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
        | todo       | Sources/B.swift:3  |
      Then Violations lists:
        | rule       | at                 | mark | found    |
        | force_cast | Sources/A.swift:12 |      | 09:00:00 |
        | todo       | Sources/B.swift:3  |      | 10:00:00 |

  Rule: A violation that SwiftLint stops reporting takes its mark with it

    # Turning the rule off for a while does this too, or excluding the file.
    Scenario: A violation that comes back is a new one
      Given it is 09:00:00
      And the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint reports nothing
      Then Violations lists nothing
      When it is 10:00:00
      And the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
      Then Violations lists:
        | rule       | at                 | mark | found    |
        | force_cast | Sources/A.swift:12 |      | 10:00:00 |

    # The app knows a violation by its rule, file, line and message. The question is whether an edit elsewhere in the
    # file, or a new name for it, should cost the user the mark.
    @undecided
    Scenario Outline: A violation with <what> is a new one, without the mark
      Given the user analyzes the project, and SwiftLint reports:
        | rule                  | at                 | message                                                                |
        | cyclomatic_complexity | Sources/A.swift:12 | Function should have complexity 10 or less; currently complexity is 12 |
      And the user suppresses cyclomatic_complexity at Sources/A.swift:12, since "It reads best in one piece"
      When the user analyzes the project, and SwiftLint reports:
        | rule                  | at   | message   |
        | cyclomatic_complexity | <at> | <message> |
      Then Violations lists:
        | rule                  | at   | mark | message   |
        | cyclomatic_complexity | <at> |      | <message> |

      Examples:
        | what            | at                 | message                                                                |
        | another line    | Sources/A.swift:13 | Function should have complexity 10 or less; currently complexity is 12 |
        | another message | Sources/A.swift:12 | Function should have complexity 10 or less; currently complexity is 13 |
        | another file    | Sources/B.swift:12 | Function should have complexity 10 or less; currently complexity is 12 |

    # Here the user has put another cast at the start of the line. Any of them could be the suppressed one, and a mark
    # on the wrong one would hide a violation nobody has looked at.
    Scenario: Where an edit leaves it unclear which violation in a line had the mark, none has it
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                    |
        | force_cast | Sources/A.swift:12:17 |
      And the user suppresses force_cast at Sources/A.swift:12:17, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                    |
        | force_cast | Sources/A.swift:12:5  |
        | force_cast | Sources/A.swift:12:30 |
      Then Violations lists:
        | rule       | at                    | mark |
        | force_cast | Sources/A.swift:12:5  |      |
        | force_cast | Sources/A.swift:12:30 |      |

  Rule: A marked violation stays in the list, and the Dashboard leaves it out

    Scenario: The Dashboard counts neither suppressed nor resolved violations
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | severity |
        | force_cast | Sources/A.swift:12 | error    |
        | force_cast | Sources/A.swift:20 | error    |
        | todo       | Sources/B.swift:3  | warning  |
        | todo       | Sources/B.swift:9  | warning  |
      When the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      And the user marks todo at Sources/B.swift:3 as resolved
      Then the Dashboard shows 1 for Errors and 1 for Warnings
      And Violations lists:
        | rule       | at                 | mark                                |
        | force_cast | Sources/A.swift:12 | Suppressed: Objective-C returns Any |
        | force_cast | Sources/A.swift:20 |                                     |
        | todo       | Sources/B.swift:3  | Resolved                            |
        | todo       | Sources/B.swift:9  |                                     |

    # The question is whether Rule Detail should leave out resolved violations too, as the Dashboard does.
    @undecided
    Scenario: Rule Detail leaves out suppressed violations, but counts resolved ones
      Given the user analyzes the project, and SwiftLint reports:
        | rule | at                 |
        | todo | Sources/B.swift:3  |
        | todo | Sources/B.swift:9  |
        | todo | Sources/B.swift:15 |
      When the user suppresses todo at Sources/B.swift:3, since "Tracked elsewhere"
      And the user marks todo at Sources/B.swift:9 as resolved
      Then Rule Detail shows "2" for the violations of todo
      And the Dashboard shows 0 for Errors and 1 for Warnings

  Rule: A project with no violations is not the same as one that hasn't been analyzed

    Scenario: Before the first analysis there are no counts
      Then Violations lists nothing
      And the Dashboard shows — for Errors and — for Warnings
      And Rule Detail shows "Not analyzed yet" for the violations of todo

    Scenario: A first analysis that fails leaves the project not analyzed
      When the user analyzes the project, and SwiftLint fails
      Then the Dashboard shows — for Errors and — for Warnings
      And Rule Detail shows "Not analyzed yet" for the violations of todo

    Scenario: A clean project has counts of 0, also after the app is opened again
      When the user analyzes the project, and SwiftLint reports nothing
      Then the Dashboard shows 0 for Errors and 0 for Warnings
      When the user quits the app and opens the project again
      Then the Dashboard shows 0 for Errors and 0 for Warnings
      And Rule Detail shows "0" for the violations of todo

  Rule: Too many warnings for warning_threshold is said once, above the list

    # SwiftLint reports this as an error about no file and no line, so there is nothing to open or suppress.
    Scenario: The error isn't one of the violations
      When the user analyzes the project, and SwiftLint reports:
        | rule              | at                | severity | message                                     |
        | todo              | Sources/B.swift:3 | warning  | TODOs should be resolved (tidy up)          |
        | warning_threshold |                   | error    | Number of warnings exceeded threshold of 1. |
      Then the app says SwiftLint fails the project: "Number of warnings exceeded threshold of 1."
      And Violations lists:
        | rule | at                | mark |
        | todo | Sources/B.swift:3 |      |
      And the Dashboard shows 0 for Errors and 1 for Warnings

    Scenario: It goes once an analysis has fewer warnings
      Given the user analyzes the project, and SwiftLint reports:
        | rule              | at                | severity | message                                     |
        | todo              | Sources/B.swift:3 | warning  | TODOs should be resolved (tidy up)          |
        | warning_threshold |                   | error    | Number of warnings exceeded threshold of 1. |
      When the user analyzes the project, and SwiftLint reports nothing
      Then the app doesn't say SwiftLint fails the project

  Rule: The violations and their marks belong to a project the app remembers

    Scenario: The project comes back with its marks from the list of 10 recent ones
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user opens 9 other projects, then this one again
      Then Violations lists:
        | rule       | at                 | mark                                |
        | force_cast | Sources/A.swift:12 | Suppressed: Objective-C returns Any |

    # The same goes for a project the user removes from the list, and for all of them with Clear. The question is whether
    # the marks should be lost with it, since the app doesn't say so.
    @undecided
    Scenario: A project that has dropped off that list starts again without them
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user opens 10 other projects, then this one again
      Then the Dashboard shows — for Errors and — for Warnings
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                 |
        | force_cast | Sources/A.swift:12 |
      Then Violations lists:
        | rule       | at                 | mark |
        | force_cast | Sources/A.swift:12 |      |
