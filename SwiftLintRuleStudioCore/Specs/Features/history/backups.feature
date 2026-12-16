Feature: When the app backs up the .swiftlint.yml, which backups it keeps, and what a restore does
  Version History lists the backups the app has of the project's .swiftlint.yml, newest first, and can bring any of them
  back. The app keeps them in a folder of its own, outside the project.

  The clock stands still in a scenario until a step moves it, and starts at 09:00:00.

  Rule: A save backs up the file it replaces, unless the newest backup has it already

    Scenario: Each save adds the file as it was before
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      Then Version History lists no backups
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 140   |
      And it is 10:30:00
      And the user turns off the standard rule todo
      Then Version History lists these backups:
        | taken    | file             |
        | 10:30:00 | line_length: 140 |
        | 09:00:00 | line_length: 120 |

    Scenario: A change made outside the app is backed up by the next save
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      When the .swiftlint.yml becomes:
        """yaml
        line_length: 160 # edited by hand
        """
      Then Version History lists no backups
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 140   |
      Then Version History lists these backups:
        | taken    | file                              |
        | 09:00:00 | line_length: 160 # edited by hand |

    Scenario: A file that is the same as the newest backup isn't backed up again
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 140   |
      And the .swiftlint.yml becomes:
        """yaml
        line_length: 120
        """
      And it is 10:30:00
      And the user saves these settings of line_length:
        | setting | value |
        | warning | 160   |
      Then Version History lists these backups:
        | taken    | file             |
        | 09:00:00 | line_length: 120 |

    Scenario: Two saves in the same second make two backups, the later one a second on
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 140   |
      And the user saves these settings of line_length:
        | setting | value |
        | warning | 160   |
      Then Version History lists these backups:
        | taken    | file             |
        | 09:00:01 | line_length: 140 |
        | 09:00:00 | line_length: 120 |

    Scenario: A change the app refuses makes no backup
      Given the .swiftlint.yml:
        """yaml
        only_rules: [force_cast]
        """
      When the user turns off the standard rule force_cast
      Then the app refuses, since only_rules would be empty
      And Version History lists no backups

  Rule: After a save the app keeps 50 backups, the oldest and the 49 newest

    The oldest is the file as it was before the app first changed it.

    Scenario: The oldest stays, and those after it go
      Given the .swiftlint.yml:
        """yaml
        line_length: 100
        """
      When each minute the user saves line_length, from 101 to 160
      Then Version History lists 50 backups
      And Version History has a backup of these files or not:
        | file             | listed |
        | line_length: 100 | yes    |
        | line_length: 101 | no     |
        | line_length: 110 | no     |
        | line_length: 111 | yes    |
        | line_length: 159 | yes    |

    # There are 51 backups after the last save, and two of them are of line_length: 148. Were it not for that, 101 would
    # go.
    Scenario: A backup that a newer one repeats goes first
      Given the .swiftlint.yml:
        """yaml
        line_length: 100
        """
      When each minute the user saves line_length, from 101 to 149
      And the user restores the backup from 09:49:00
      Then the .swiftlint.yml is now:
        """yaml
        line_length: 148
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 150   |
      Then Version History lists 50 backups
      And Version History has a backup of these files or not:
        | file             | listed |
        | line_length: 100 | yes    |
        | line_length: 101 | yes    |
        | line_length: 148 | yes    |
        | line_length: 149 | yes    |

    Scenario: The user can keep fewer, and then the oldest goes too
      Given the .swiftlint.yml:
        """yaml
        line_length: 100
        """
      When each minute the user saves line_length, from 101 to 110
      And the user keeps only the last 5 backups
      Then Version History lists these backups:
        | taken    | file             |
        | 09:10:00 | line_length: 109 |
        | 09:09:00 | line_length: 108 |
        | 09:08:00 | line_length: 107 |
        | 09:07:00 | line_length: 106 |
        | 09:06:00 | line_length: 105 |

  Rule: A restore puts the backup in the file's place, and backs up the file first

    Scenario: The whole file comes back, and the restore can be undone
      Given the .swiftlint.yml:
        """yaml
        # Ours
        line_length: 120 # agreed

        reporter: json
        """
      When the .swiftlint.yml becomes:
        """yaml
        line_length: 140
        """
      And the user saves these settings of line_length:
        | setting | value |
        | warning | 150   |
      Then Version History lists these backups:
        | taken    | file             |
        | 09:00:00 | line_length: 140 |
      When it is 10:30:00
      And the user restores the backup from 09:00:00
      Then the .swiftlint.yml is now:
        """yaml
        line_length: 140
        """
      And Version History lists these backups:
        | taken    | file             |
        | 10:30:00 | line_length: 150 |
        | 09:00:00 | line_length: 140 |
      When the user restores the backup from 10:30:00
      Then the .swiftlint.yml is now:
        """yaml
        line_length: 150
        """

    Scenario: A restore removes no backup, so there can be 51 until the next save
      Given the .swiftlint.yml:
        """yaml
        line_length: 100
        """
      When each minute the user saves line_length, from 101 to 160
      And the user restores the backup from 09:01:00
      Then the .swiftlint.yml is now:
        """yaml
        line_length: 100
        """
      And Version History lists 51 backups
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 120   |
      Then Version History lists 50 backups

    # Of two backups with the same text the app removes the older. Once the first file is restored and changed again,
    # its older backup goes, the next version is the oldest, and 49 saves later the first file is gone. Should the
    # backup that stays be the older one, when it is the oldest of all?
    @undecided
    Scenario: Once restored, the oldest backup can be lost
      Given the .swiftlint.yml:
        """yaml
        line_length: 100
        """
      When each minute the user saves line_length, from 101 to 160
      And the user restores the backup from 09:01:00
      And each minute the user saves line_length, from 201 to 260
      Then Version History lists 50 backups
      And Version History has a backup of these files or not:
        | file             | listed |
        | line_length: 100 | no     |
        | line_length: 111 | yes    |
        | line_length: 259 | yes    |

  Rule: Backups in the project folder stay there until the user moves them

    Earlier versions of the app kept their backups beside the .swiftlint.yml. Version History lists them with the
    others, says how many there are, and offers to move them out of the project.

    Scenario: A save leaves them where they are, and doesn't count them
      Given the .swiftlint.yml:
        """yaml
        line_length: 100
        """
      And the project folder has these backups:
        | taken    | file            |
        | 07:00:00 | line_length: 80 |
        | 08:00:00 | line_length: 90 |
      When each minute the user saves line_length, from 101 to 160
      Then Version History lists 52 backups
      And the project folder has 2 backups

    Scenario: Moved out, they are listed as before, and still don't count
      Given the .swiftlint.yml:
        """yaml
        line_length: 100
        """
      And the project folder has these backups:
        | taken    | file            |
        | 07:00:00 | line_length: 80 |
        | 08:00:00 | line_length: 90 |
      When the user moves the backups out of the project
      Then the project folder has 0 backups
      And Version History lists these backups:
        | taken    | file            |
        | 08:00:00 | line_length: 90 |
        | 07:00:00 | line_length: 80 |
      When each minute the user saves line_length, from 101 to 160
      Then Version History lists 52 backups

    Scenario: A backup that can't go to the Trash stays in the project, and is listed once
      Given the .swiftlint.yml:
        """yaml
        line_length: 100
        """
      And the project folder has these backups:
        | taken    | file            |
        | 08:00:00 | line_length: 90 |
      And nothing can go to the Trash
      When the user moves the backups out of the project
      Then the project folder has 1 backups
      And Version History lists these backups:
        | taken    | file            |
        | 08:00:00 | line_length: 90 |

    # They are deleted, not moved to the Trash, as the app's own are.
    Scenario: Keeping fewer backups deletes those in the project folder too
      Given the .swiftlint.yml:
        """yaml
        line_length: 100
        """
      And the project folder has these backups:
        | taken    | file            |
        | 07:00:00 | line_length: 80 |
        | 08:00:00 | line_length: 90 |
      When each minute the user saves line_length, from 101 to 104
      And the user keeps only the last 5 backups
      Then the project folder has 1 backups
      And Version History has a backup of these files or not:
        | file             | listed |
        | line_length: 80  | no     |
        | line_length: 90  | yes    |
        | line_length: 100 | yes    |
