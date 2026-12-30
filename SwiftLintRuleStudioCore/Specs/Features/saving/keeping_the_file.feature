Feature: What a save changes in the file, and what it leaves as it was
  A save edits the .swiftlint.yml instead of writing a new one, so that what people wrote in it stays: their comments,
  blank lines, order and quotes. Only the lines the change is about are different.

  These scenarios change a rule's severity, as Set Severity does in the Rule Browser, or its settings, as Rule Detail's
  form does. The file that follows is the whole file as saved. What turning a rule on or off changes is in
  rules/toggling_rules.feature.

  Rule: The sections a change isn't about stay as they were

    Scenario: Comments, blank lines, quotes and layout
      Given the .swiftlint.yml:
        """yaml
        # Agreed with the team


        swiftlint_version: "0.65" # a number in quotes is text
        disabled_rules: [todo,   line_length]

        # Not our code
        excluded:
            # Made by a script
            - Generated # every week

            - 'Pods'
        custom_rules:
          no_print:
            regex: |
              print\(
              # this line is part of the text
            message: "Use the log: always"

        type_body_length:
          warning: 300
        # Nothing below this line
        """
      When the user saves these settings of type_body_length:
        | setting | value |
        | warning | 400   |
      Then the .swiftlint.yml is now:
        """yaml
        # Agreed with the team


        swiftlint_version: "0.65" # a number in quotes is text
        disabled_rules: [todo,   line_length]

        # Not our code
        excluded:
            # Made by a script
            - Generated # every week

            - 'Pods'
        custom_rules:
          no_print:
            regex: |
              print\(
              # this line is part of the text
            message: "Use the log: always"

        type_body_length:
          warning: 400
        # Nothing below this line
        """

    Scenario: A comment below a regex of several lines, in a file indented by four
      Given the .swiftlint.yml:
        """yaml
        custom_rules:
            no_print:
                regex: |-
                    print\(
                    # this line is part of the text
                # Use the log
        todo: error
        """
      When the user sets the severity of force_cast to error
      Then the .swiftlint.yml is now:
        """yaml
        custom_rules:
            no_print:
                regex: |-
                    print\(
                    # this line is part of the text
                # Use the log
        todo: error
        force_cast:
          severity: error
        """

    # With |+ the blank lines below the text are part of it.
    Scenario: A regex after |+, with comments between the rule's options
      Given the .swiftlint.yml:
        """yaml
        custom_rules:
          no_print:
            # Use the log
            severity: error
            regex: |+
              print

        todo: error # Before the release
        """
      When the user sets the severity of force_cast to error
      Then the .swiftlint.yml is now:
        """yaml
        custom_rules:
          no_print:
            # Use the log
            severity: error
            regex: |+
              print

        todo: error # Before the release

        force_cast:
          severity: error
        """

    Scenario: Sections that repeat another by its anchor, whole or with a merge key
      Given the .swiftlint.yml:
        """yaml
        function_body_length: &limits
          warning: 50 # for now
          error: 100

        # The same
        closure_body_length: *limits

        type_body_length:
          <<: *limits
          error: 400
        """
      When the user sets the severity of force_cast to error
      Then the .swiftlint.yml is now:
        """yaml
        function_body_length: &limits
          warning: 50 # for now
          error: 100

        # The same
        closure_body_length: *limits

        type_body_length:
          <<: *limits
          error: 400

        force_cast:
          severity: error
        """

    # yamllint asks for this line by default. It means nothing to SwiftLint.
    Scenario: A file that starts with ---
      Given the .swiftlint.yml:
        """yaml
        # Agreed with the team
        ---
        # Not our code
        excluded:
          # Made by a script
          - Generated # every week

        reporter: json
        """
      When the user sets the severity of force_cast to error
      Then the .swiftlint.yml is now:
        """yaml
        # Agreed with the team
        ---
        # Not our code
        excluded:
          # Made by a script
          - Generated # every week

        reporter: json

        force_cast:
          severity: error
        """

    Scenario: Lists of one, written without a list
      Given the .swiftlint.yml:
        """yaml
        excluded: Pods # not our code
        disabled_rules: 'todo'
        """
      When the user sets the severity of force_cast to error
      Then the .swiftlint.yml is now:
        """yaml
        excluded: Pods # not our code
        disabled_rules: 'todo'
        force_cast:
          severity: error
        """

    # To SwiftLint an empty path is the folder the file is in.
    Scenario: An empty path in included
      Given the .swiftlint.yml:
        """yaml
        included:
          - Sources
          - ""
        """
      When the user sets the severity of force_cast to error
      Then the .swiftlint.yml is now:
        """yaml
        included:
          - Sources
          - ""
        force_cast:
          severity: error
        """

  Rule: In a rule's settings, only the lines that change are written again

    Scenario: A setting changes, one is added, and one goes back to its default
      Given the .swiftlint.yml:
        """yaml
        line_length: # for wide screens
          # Agreed in May
          warning: 120
          ignores_urls: true # they can't be broken
          ignores_function_declarations: true
        """
      When the user saves these settings of line_length:
        | setting                       | value |
        | warning                       | 140   |
        | ignores_function_declarations |       |
        | ignores_comments              | true  |
      Then the .swiftlint.yml is now:
        """yaml
        line_length: # for wide screens
          # Agreed in May
          warning: 140
          ignores_urls: true # they can't be broken
          ignores_comments: true
        """

    Scenario: A setting that is commented out below the others
      Given the .swiftlint.yml:
        """yaml
        line_length:
          # Agreed in May
          warning: 120
          # Nobody reads this far
          error: 200
          # ignores_urls: true
        reporter: json
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 140   |
      Then the .swiftlint.yml is now:
        """yaml
        line_length:
          # Agreed in May
          warning: 140
          # Nobody reads this far
          error: 200
          # ignores_urls: true
        reporter: json
        """

    # SwiftLint refuses a setting of the wrong type, so "15.0" can't lose its quotes.
    Scenario: The other settings keep their type
      Given the .swiftlint.yml:
        """yaml
        deployment_target:
          iOS_deployment_target: "15.0"
          macOS_deployment_target: '14'
        """
      When the user sets the severity of deployment_target to error
      Then the .swiftlint.yml is now:
        """yaml
        deployment_target:
          iOS_deployment_target: "15.0"
          macOS_deployment_target: '14'
          severity: error
        """

    # It may be about the old value, but nothing would say that it went.
    Scenario: A comment at the end of a line stays when the line changes
      Given the .swiftlint.yml:
        """yaml
        line_length:
          warning: 120   # agreed with the team
        type_body_length: 300 # agreed with the team
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 140   |
      And the user saves these settings of type_body_length:
        | setting | value |
        | warning | 400   |
      Then the .swiftlint.yml is now:
        """yaml
        line_length:
          warning: 140   # agreed with the team
        type_body_length: 400 # agreed with the team
        """

    Scenario: A # in a text doesn't start a comment
      Given the .swiftlint.yml:
        """yaml
        file_header:
          required_string: "# Ours" # as the lawyers want it
          severity: warning # for now
        """
      When the user sets the severity of file_header to error
      Then the .swiftlint.yml is now:
        """yaml
        file_header:
          required_string: "# Ours" # as the lawyers want it
          severity: error # for now
        """
      When the user saves these settings of file_header:
        | setting         | value    |
        | required_string | // Yours |
      Then the .swiftlint.yml is now:
        """yaml
        file_header:
          required_string: // Yours # as the lawyers want it
          severity: error # for now
        """

    # As above a rule that leaves a list. It would read as a note on the next setting.
    Scenario: The comment directly above a setting goes with it
      Given the .swiftlint.yml:
        """yaml
        line_length:
          warning: 120
          # About the whole rule

          # They read well as they are,
          # so leave them
          ignores_function_declarations: true # for now
          # They can't be broken
          ignores_urls: true
        """
      When the user saves these settings of line_length:
        | setting                       | value |
        | ignores_function_declarations |       |
      Then the .swiftlint.yml is now:
        """yaml
        line_length:
          warning: 120
          # About the whole rule

          # They can't be broken
          ignores_urls: true
        """

    Scenario: The section goes with its last setting, and the comment above it too
      Given the .swiftlint.yml:
        """yaml
        included:
          - Sources

        # They can't be broken
        line_length:
          ignores_urls: true

        # For the next release
        todo: error
        """
      When the user saves these settings of line_length:
        | setting      | value |
        | ignores_urls |       |
      Then the .swiftlint.yml is now:
        """yaml
        included:
          - Sources

        # For the next release
        todo: error
        """

  Rule: Settings written on one line stay on one line only while they fit there

    Scenario: A limit on its own stays on its own, until the rule has another setting
      Given the .swiftlint.yml:
        """yaml
        line_length: 120
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 140   |
      Then the .swiftlint.yml is now:
        """yaml
        line_length: 140
        """
      When the user saves these settings of line_length:
        | setting | value |
        | error   | 200   |
      Then the .swiftlint.yml is now:
        """yaml
        line_length:
          error: 200
          warning: 140
        """

    Scenario: A severity on its own is kept when the rule gets an option
      Given the .swiftlint.yml:
        """yaml
        # No exceptions
        trailing_whitespace: error

        todo: warning
        """
      When the user saves these settings of trailing_whitespace:
        | setting             | value |
        | ignores_empty_lines | true  |
      Then the .swiftlint.yml is now:
        """yaml
        # No exceptions
        trailing_whitespace:
          ignores_empty_lines: true
          severity: error

        todo: warning
        """

    Scenario: A severity on its own becomes a section when it changes
      Given the .swiftlint.yml:
        """yaml
        force_cast: error # no exceptions
        """
      When the user sets the severity of force_cast to warning
      Then the .swiftlint.yml is now:
        """yaml
        force_cast: # no exceptions
          severity: warning
        """

  Rule: A new section goes at the end

    Scenario Outline: It follows a blank line if the file's other sections do, as in a file with <style>
      Given the .swiftlint.yml:
        """yaml
        reporter: json<gap>
        included:
          - Sources
        """
      When the user sets the severity of force_cast to error
      Then the .swiftlint.yml is now:
        """yaml
        reporter: json<gap>
        included:
          - Sources<gap>
        force_cast:
          severity: error
        """

      Examples:
        | style                        | gap |
        | no blank lines               |     |
        | blank lines between sections | \n  |

  Rule: A rule that is off gets no severity

    SwiftLint warns on every run about settings for a rule that is off, which is why turning a rule off removes them.

    Scenario: A rule in disabled_rules
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        """
      When the user sets the severity of todo to error
      Then the app leaves out these rules, since they are off:
        | rule |
        | todo |
      And the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - todo
        """

    Scenario: Rules that are on and rules that are off, together
      Given the .swiftlint.yml:
        """yaml
        disabled_rules:
          - todo
        opt_in_rules:
          - empty_count
        """
      When the user sets the severity of these rules to error:
        | rule          | kind     |
        | empty_count   | opt-in   |
        | explicit_init | opt-in   |
        | force_cast    | standard |
        | todo          | standard |
        | unused_import | analyzer |
      Then the app leaves out these rules, since they are off:
        | rule          |
        | explicit_init |
        | todo          |
        | unused_import |
      And the .swiftlint.yml is now:
        """yaml
        disabled_rules:
          - todo
        opt_in_rules:
          - empty_count
        empty_count:
          severity: error
        force_cast:
          severity: error
        """

    Scenario: A rule only_rules doesn't list
      Given the .swiftlint.yml:
        """yaml
        only_rules:
          - force_cast
        """
      When the user sets the severity of these rules to error:
        | rule       | kind     |
        | force_cast | standard |
        | todo       | standard |
      Then the app leaves out these rules, since they are off:
        | rule |
        | todo |
      And the .swiftlint.yml is now:
        """yaml
        only_rules:
          - force_cast
        force_cast:
          severity: error
        """

  Rule: What can't be edited in place is written out again

    The values stay the same. The comments, blank lines and order in what is written out again don't, but for a comment
    at the end of its first line.

    Scenario: A rule's settings with a list among them
      Given the .swiftlint.yml:
        """yaml
        identifier_name: # not in tests
          # Coordinates
          excluded: [x, y]
          min_length: 2

        # Nothing is urgent
        todo: warning
        """
      When the user saves these settings of identifier_name:
        | setting    | value |
        | min_length | 3     |
      Then the .swiftlint.yml is now:
        """yaml
        identifier_name: # not in tests
          excluded:
            - x
            - y
          min_length: 3

        # Nothing is urgent
        todo: warning
        """

    Scenario: A rule that takes settings from another by a merge key, once its own change
      Given the .swiftlint.yml:
        """yaml
        function_body_length: &limits
          warning: 50 # for now
          error: 100

        # A little more
        closure_body_length:
          <<: *limits
          error: 120
        """
      When the user saves these settings of closure_body_length:
        | setting | value |
        | warning | 60    |
      Then the .swiftlint.yml is now:
        """yaml
        function_body_length: &limits
          warning: 50 # for now
          error: 100

        # A little more
        closure_body_length:
          error: 120
          warning: 60
        """

    # What the others have stays the same, so they no longer repeat it.
    Scenario: A section others repeat by its anchor
      Given the .swiftlint.yml:
        """yaml
        function_body_length: &limits
          warning: 50
          error: 100

        # The same
        closure_body_length: *limits
        """
      When the user saves these settings of function_body_length:
        | setting | value |
        | warning | 60    |
      Then the .swiftlint.yml is now:
        """yaml
        function_body_length:
          error: 100
          warning: 60

        # The same
        closure_body_length:
          error: 100
          warning: 50
        """

    Scenario: A whole file written in braces
      Given the .swiftlint.yml:
        """yaml
        {included: [Sources], swiftlint_version: "0.65"}
        """
      When the user sets the severity of force_cast to error
      Then the .swiftlint.yml is now:
        """yaml
        included:
          - Sources
        force_cast:
          severity: error
        swiftlint_version: "0.65"
        """
