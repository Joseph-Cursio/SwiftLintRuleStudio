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

  Rule: A violation keeps its mark for as long as SwiftLint reports it in the same line of code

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

    # Setting the rule's severity in the .swiftlint.yml does the first, and indenting the line the second.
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

    Scenario: A violation keeps its mark when its line moves
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                         |
        | force_cast | Sources/A.swift:12 | let view = object as! NSView |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                         |
        | force_cast | Sources/A.swift:12 | let cell = item as! NSCell   |
        | force_cast | Sources/A.swift:16 | let view = object as! NSView |
      Then Violations lists:
        | rule       | at                 | mark                                |
        | force_cast | Sources/A.swift:12 |                                     |
        | force_cast | Sources/A.swift:16 | Suppressed: Objective-C returns Any |

    Scenario: A violation keeps its mark when SwiftLint counts something else in it
      Given the user analyzes the project, and SwiftLint reports:
        | rule                  | at                 | message                                                                | code           |
        | cyclomatic_complexity | Sources/A.swift:12 | Function should have complexity 10 or less; currently complexity is 12 | func parse() { |
      And the user suppresses cyclomatic_complexity at Sources/A.swift:12, since "It reads best in one piece"
      When the user analyzes the project, and SwiftLint reports:
        | rule                  | at                 | message                                                                | code           |
        | cyclomatic_complexity | Sources/A.swift:14 | Function should have complexity 10 or less; currently complexity is 13 | func parse() { |
      Then Violations lists:
        | rule                  | at                 | mark                                   | message                                                                |
        | cyclomatic_complexity | Sources/A.swift:14 | Suppressed: It reads best in one piece | Function should have complexity 10 or less; currently complexity is 13 |

    Scenario: Lines that are the same each keep their own mark when they move together
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                    |
        | force_cast | Sources/A.swift:12 | return value as! String |
        | force_cast | Sources/A.swift:15 | return value as! String |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                    |
        | force_cast | Sources/A.swift:15 | return value as! String |
        | force_cast | Sources/A.swift:18 | return value as! String |
      Then Violations lists:
        | rule       | at                 | mark                                |
        | force_cast | Sources/A.swift:15 | Suppressed: Objective-C returns Any |
        | force_cast | Sources/A.swift:18 |                                     |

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

    Scenario: A violation in a line that was edited is a new one
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                         |
        | force_cast | Sources/A.swift:12 | let view = object as! NSView |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                         |
        | force_cast | Sources/A.swift:12 | let view = window as! NSView |
      Then Violations lists:
        | rule       | at                 | mark |
        | force_cast | Sources/A.swift:12 |      |

    Scenario: A violation in a file with a new name is a new one
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                         |
        | force_cast | Sources/A.swift:12 | let view = object as! NSView |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                         |
        | force_cast | Sources/B.swift:12 | let view = object as! NSView |
      Then Violations lists:
        | rule       | at                 | mark |
        | force_cast | Sources/B.swift:12 |      |

    # Here the user has copied the line, and moved both. A mark on the wrong one would hide a violation nobody has
    # looked at.
    Scenario: Where it isn't clear which of several equal lines had the mark, none has it
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                    |
        | force_cast | Sources/A.swift:12 | return value as! String |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | code                    |
        | force_cast | Sources/A.swift:15 | return value as! String |
        | force_cast | Sources/A.swift:18 | return value as! String |
      Then Violations lists:
        | rule       | at                 | mark |
        | force_cast | Sources/A.swift:15 |      |
        | force_cast | Sources/A.swift:18 |      |

  Rule: The user can take a mark off again

    Scenario: An unsuppressed violation counts again, without the reason
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | severity |
        | force_cast | Sources/A.swift:12 | error    |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user unsuppresses force_cast at Sources/A.swift:12
      Then the Dashboard shows 1 for Errors and 0 for Warnings
      And Violations lists:
        | rule       | at                 | mark |
        | force_cast | Sources/A.swift:12 |      |
      When the user suppresses force_cast at Sources/A.swift:12, since "Checked just above"
      Then Violations lists:
        | rule       | at                 | mark                           |
        | force_cast | Sources/A.swift:12 | Suppressed: Checked just above |

    # A resolved violation that SwiftLint still reports stays resolved until the user reopens it.
    Scenario: A reopened violation stays open in the next analysis
      Given the user analyzes the project, and SwiftLint reports:
        | rule | at                |
        | todo | Sources/B.swift:3 |
      And the user marks todo at Sources/B.swift:3 as resolved
      When the user analyzes the project, and SwiftLint reports:
        | rule | at                |
        | todo | Sources/B.swift:3 |
      Then Violations lists:
        | rule | at                | mark     |
        | todo | Sources/B.swift:3 | Resolved |
      When the user reopens todo at Sources/B.swift:3
      And the user analyzes the project, and SwiftLint reports:
        | rule | at                |
        | todo | Sources/B.swift:3 |
      Then Violations lists:
        | rule | at                | mark |
        | todo | Sources/B.swift:3 |      |

    Scenario: Taking one mark off leaves the other
      Given the user analyzes the project, and SwiftLint reports:
        | rule | at                |
        | todo | Sources/B.swift:3 |
      And the user suppresses todo at Sources/B.swift:3, since "Tracked elsewhere"
      And the user marks todo at Sources/B.swift:3 as resolved
      When the user reopens todo at Sources/B.swift:3
      Then Violations lists:
        | rule | at                | mark                          |
        | todo | Sources/B.swift:3 | Suppressed: Tracked elsewhere |

  # The Dock badge and the notification after an analysis count as the Dashboard does. The cards above the list, and an
  # export, have every violation.
  Rule: A marked violation stays in the list, and the Dashboard and Rule Detail leave it out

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

    Scenario: Rule Detail counts neither suppressed nor resolved violations
      Given the user analyzes the project, and SwiftLint reports:
        | rule | at                 |
        | todo | Sources/B.swift:3  |
        | todo | Sources/B.swift:9  |
        | todo | Sources/B.swift:15 |
      When the user suppresses todo at Sources/B.swift:3, since "Tracked elsewhere"
      And the user marks todo at Sources/B.swift:9 as resolved
      Then Rule Detail shows "1" for the violations of todo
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

  Rule: The violations and their marks belong to the project, and wait for it to be opened again

    # The list of recent projects has 10. The same goes for a project the user removes from the list, and for all of them
    # with Clear.
    Scenario: A project that has dropped off the recent list comes back with its marks
      Given the user analyzes the project, and SwiftLint reports:
        | rule       | at                 | severity |
        | force_cast | Sources/A.swift:12 | error    |
        | force_cast | Sources/A.swift:20 | error    |
      And the user suppresses force_cast at Sources/A.swift:12, since "Objective-C returns Any"
      When the user opens 10 other projects, then this one again
      Then the Dashboard shows 1 for Errors and 0 for Warnings
      And Violations lists:
        | rule       | at                 | mark                                |
        | force_cast | Sources/A.swift:12 | Suppressed: Objective-C returns Any |
        | force_cast | Sources/A.swift:20 |                                     |
