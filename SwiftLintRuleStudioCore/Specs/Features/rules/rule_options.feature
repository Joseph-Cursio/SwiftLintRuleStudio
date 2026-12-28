Feature: The options of a rule that Rule Detail offers, and what it shows for them
  Many rules have options besides their severity, such as line_length's limits. The app has no list of its own: it asks
  the SwiftLint installed, which prints a rule's options with their defaults, and makes a form of them. While the rule is
  on, Rule Detail shows that form. The Explorer edition never has one: the SwiftLint built into it doesn't give the app a
  rule's options.

  What SwiftLint prints here is what SwiftLint 0.65.1 prints. What a save does to the lines of the file is in
  saving/keeping_the_file.feature.

  Rule: The form has what SwiftLint prints, in the same order

    # The severity isn't among them. It is set in the Rule Browser, with Set Severity.
    Scenario: Numbers, switches, texts and lists
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - indentation_width
          - sorted_imports
          - implicit_return
        """
      And SwiftLint prints these options of indentation_width:
        """yaml
        indentation_width:
          severity: warning
          indentation_width: 4
          include_comments: true
          include_compiler_directives: true
          include_multiline_strings: true
          include_multiline_conditions: false
        """
      And SwiftLint prints these options of sorted_imports:
        """yaml
        sorted_imports:
          severity: warning
          grouping: names
        """
      And SwiftLint prints these options of implicit_return:
        """yaml
        implicit_return:
          severity: warning
          included: [closure, function, getter, initializer, subscript]
        """
      Then Rule Detail offers these options of indentation_width:
        | option                       | control | value | default |
        | indentation_width            | number  | 4     | 4       |
        | include_comments             | switch  | true  | true    |
        | include_compiler_directives  | switch  | true  | true    |
        | include_multiline_strings    | switch  | true  | true    |
        | include_multiline_conditions | switch  | false | false   |
      And Rule Detail offers these options of sorted_imports:
        | option   | control | value | default |
        | grouping | text    | names | names   |
      And Rule Detail offers these options of implicit_return:
        | option   | control | value                                               | default                                             |
        | included | list    | [closure, function, getter, initializer, subscript] | [closure, function, getter, initializer, subscript] |

    Scenario: A rule with nothing but a severity
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        """
      And SwiftLint prints these options of force_cast:
        """yaml
        force_cast:
          severity: error
        """
      Then Rule Detail offers no options of force_cast

    # YAML has no \+ in double quotes. SwiftLint prints the text as it is.
    Scenario: A text that SwiftLint prints with a backslash in it
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - file_name
        """
      And SwiftLint prints these options of file_name:
        """yaml
        file_name:
          severity: warning
          excluded: ["LinuxMain.swift", "main.swift"]
          excluded_paths: []
          prefix_pattern: ""
          suffix_pattern: "\+.*"
          nested_type_separator: "."
          require_fully_qualified_names: false
        """
      Then Rule Detail offers these options of file_name:
        | option                        | control | value                         | default                       |
        | excluded                      | list    | [LinuxMain.swift, main.swift] | [LinuxMain.swift, main.swift] |
        | excluded_paths                | list    | []                            | []                            |
        | prefix_pattern                | text    | ""                            | ""                            |
        | suffix_pattern                | text    | \\+.*                         | \\+.*                         |
        | nested_type_separator         | text    | .                             | .                             |
        | require_fully_qualified_names | switch  | false                         | false                         |
      When the user saves these settings of file_name:
        | setting        | value    |
        | suffix_pattern | \\+View |
      Then the .swiftlint.yml is now:
        """yaml
        opt_in_rules:
          - file_name
        file_name:
          severity: warning
          suffix_pattern: \+View
        """

  Rule: Some options are left to the file

    # The form has no control for a block of its own, such as a length's two levels, or for a number with decimals. It
    # says nothing about either. Should it name what it leaves out?
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/367
    @undecided
    Scenario: Options that are blocks, and numbers with decimals
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        """
      And SwiftLint prints these options of type_name:
        """yaml
        type_name:
          min_length:
            warning: 3
            error: 0
          max_length:
            warning: 40
            error: 1000
          excluded: []
          allowed_symbols: []
          unallowed_symbols_severity: error
          validates_start_with_lowercase: error
          validate_protocols: true
        """
      And SwiftLint prints these options of deployment_target:
        """yaml
        deployment_target:
          severity: warning
          iOSApplicationExtension_deployment_target: 7.0
          iOS_deployment_target: 7.0
          macOSApplicationExtension_deployment_target: 10.9
          macOS_deployment_target: 10.9
          tvOSApplicationExtension_deployment_target: 9.0
          tvOS_deployment_target: 9.0
          watchOSApplicationExtension_deployment_target: 1.0
          watchOS_deployment_target: 1.0
        """
      Then Rule Detail offers these options of type_name:
        | option                         | control | value | default |
        | excluded                       | list    | []    | []      |
        | allowed_symbols                | list    | []    | []      |
        | unallowed_symbols_severity     | text    | error | error   |
        | validates_start_with_lowercase | text    | error | error   |
        | validate_protocols             | switch  | true  | true    |
      And Rule Detail offers no options of deployment_target

    # file_header has four options, such as required_string, and none has a default.
    Scenario: SwiftLint doesn't print an option that has no default
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - file_header
        file_header:
          required_string: "// Copyright"
        """
      And SwiftLint prints these options of file_header:
        """yaml
        file_header:
          severity: warning
        """
      Then Rule Detail offers no options of file_header

    Scenario: SwiftLint prints a pattern of the options, not the options
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - required_enum_case
        """
      And SwiftLint prints these options of required_enum_case:
        """yaml
        required_enum_case:
          {Protocol Name}:
            {Case Name 1}: {warning|error}
            {Case Name 2}: {warning|error}
        """
      Then Rule Detail offers no options of required_enum_case

    Scenario: A save keeps what the form leaves out
      Given the .swiftlint.yml:
        """yaml
        type_name:
          min_length:
            warning: 2
          max_length: 50
          excluded:
            - ID
        """
      And SwiftLint prints these options of type_name:
        """yaml
        type_name:
          min_length:
            warning: 3
            error: 0
          max_length:
            warning: 40
            error: 1000
          excluded: []
          allowed_symbols: []
          unallowed_symbols_severity: error
          validates_start_with_lowercase: error
          validate_protocols: true
        """
      When the user saves these settings of type_name:
        | setting            | value |
        | validate_protocols | false |
      Then the .swiftlint.yml is now:
        """yaml
        type_name:
          excluded:
            - ID
          max_length: 50
          min_length:
            warning: 2
          validate_protocols: false
        """

  Rule: An option shows the file's value where it has one, and SwiftLint's default elsewhere

    Scenario: Some options are in the file
      Given the .swiftlint.yml:
        """yaml
        cyclomatic_complexity:
          warning: 15
          error: 25
        """
      And SwiftLint prints these options of cyclomatic_complexity:
        """yaml
        cyclomatic_complexity:
          warning: 10
          error: 20
          ignores_case_statements: false
        """
      Then Rule Detail offers these options of cyclomatic_complexity:
        | option                  | control | value | default |
        | warning                 | number  | 15    | 10      |
        | error                   | number  | 25    | 20      |
        | ignores_case_statements | switch  | false | false   |

    Scenario: The file has them under the rule's old name
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - unused_parameter
        variable_name:
          excluded:
            - id
            - x
        """
      And SwiftLint prints these options of identifier_name:
        """yaml
        identifier_name:
          min_length:
            warning: 3
            error: 2
          max_length:
            warning: 40
            error: 60
          excluded: ["^id$"]
          allowed_symbols: []
          unallowed_symbols_severity: error
          validates_start_with_lowercase: error
          additional_operators: []
        """
      Then Rule Detail offers these options of identifier_name:
        | option                         | control | value   | default |
        | excluded                       | list    | [id, x] | [^id$]  |
        | allowed_symbols                | list    | []      | []      |
        | unallowed_symbols_severity     | text    | error   | error   |
        | validates_start_with_lowercase | text    | error   | error   |
        | additional_operators           | list    | []      | []      |

    Scenario: Two limits in a list, and one text where a list can be
      Given the .swiftlint.yml:
        """yaml
        function_body_length: [60, 120]
        explicit_type_interface:
          excluded: local
        opt_in_rules:
          - explicit_type_interface
        """
      And SwiftLint prints these options of function_body_length:
        """yaml
        function_body_length:
          warning: 50
          error: 100
        """
      And SwiftLint prints these options of explicit_type_interface:
        """yaml
        explicit_type_interface:
          severity: warning
          excluded: []
          allow_redundancy: false
        """
      Then Rule Detail offers these options of function_body_length:
        | option  | control | value | default |
        | warning | number  | 60    | 50      |
        | error   | number  | 120   | 100     |
      And Rule Detail offers these options of explicit_type_interface:
        | option           | control | value   | default |
        | excluded         | list    | [local] | []      |
        | allow_redundancy | switch  | false   | false   |

    # SwiftLint takes only whole numbers here. With anything else in the list, it goes by the defaults.
    Scenario Outline: A list that SwiftLint can't take for limits
      Given the .swiftlint.yml:
        """yaml
        function_body_length: <list>
        """
      And SwiftLint prints these options of function_body_length:
        """yaml
        function_body_length:
          warning: 50
          error: 100
        """
      Then Rule Detail offers these options of function_body_length:
        | option  | control | value | default |
        | warning | number  | 50    | 50      |
        | error   | number  | 100   | 100     |

      Examples:
        | list        |
        | ['60', 120] |
        | [60, 120.5] |
        | []          |

    Scenario: The options a parent_config sets
      Given the file team.yml:
        """yaml
        function_body_length:
          warning: 60
          error: 120
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      And SwiftLint prints these options of function_body_length:
        """yaml
        function_body_length:
          warning: 50
          error: 100
        """
      Then Rule Detail offers these options of function_body_length:
        | option  | control | value | default |
        | warning | number  | 60    | 50      |
        | error   | number  | 120   | 100     |
      And Rule Detail says that team.yml has the settings of function_body_length

  # Not option by option: one in the .swiftlint.yml hides every one the parent_config sets.
  Rule: SwiftLint takes all of a rule's settings from the last file that has any

    Scenario Outline: The .swiftlint.yml has something for the rule too
      Given the file team.yml:
        """yaml
        line_length:
          warning: 100
          error: 150
          ignores_urls: true
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        line_length: <settings>
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
        """
      Then Rule Detail offers these options of line_length:
        | option       | control | value     | default |
        | warning      | number  | <warning> | 120     |
        | error        | number  | <error>   | 200     |
        | ignores_urls | switch  | <urls>    | false   |

      # SwiftLint can't read the last three. For line_length it takes the defaults then, not what team.yml has, and for
      # an empty list it doesn't.
      Examples:
        | settings            | warning | error | urls  |
        | {warning: 130}      | 130     | none  | false |
        | 130                 | 130     | none  | false |
        | {}                  | 120     | 200   | false |
        | [a]                 | 120     | 200   | false |
        | many                | 120     | 200   | false |
        | []                  | 100     | 150   | true  |

    Scenario: A child_config has something for the rule
      Given the file strict.yml:
        """yaml
        line_length: [80, 90]
        """
      And the .swiftlint.yml:
        """yaml
        child_config: strict.yml
        line_length:
          warning: 100
          ignores_urls: true
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
        """
      Then Rule Detail offers these options of line_length:
        | option       | control | value | default |
        | warning      | number  | 80    | 120     |
        | error        | number  | 90    | 200     |
        | ignores_urls | switch  | false | false   |
      And Rule Detail says that strict.yml has the settings of line_length

    # It says so on every run, "Invalid configuration for 'function_body_length' rule", and keeps what it had.
    Scenario Outline: A value SwiftLint rejects in the last file doesn't count
      Given the file strict.yml:
        """yaml
        function_body_length: <rejected>
        """
      And the .swiftlint.yml:
        """yaml
        child_config: strict.yml
        function_body_length:
          warning: 40
          error: 90
        """
      And SwiftLint prints these options of function_body_length:
        """yaml
        function_body_length:
          warning: 50
          error: 100
        """
      Then Rule Detail offers these options of function_body_length:
        | option  | control | value | default |
        | warning | number  | 40    | 50      |
        | error   | number  | 90    | 100     |
      When the user saves these settings of function_body_length:
        | setting | value |
        | warning | 30    |
      Then the .swiftlint.yml is now:
        """yaml
        child_config: strict.yml
        function_body_length:
          warning: 30
          error: 90
        """

      Examples:
        | rejected        |
        | error           |
        | {warning: '20'} |
        | true            |

    Scenario Outline: One option SwiftLint rejects in the last file, and none of that file's count
      Given the file strict.yml:
        """yaml
        line_length:
          warning: 80
          <option>: <rejected>
        """
      And the .swiftlint.yml:
        """yaml
        child_config: strict.yml
        line_length:
          warning: 90
          error: 150
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
          excluded_lines_patterns: []
        """
      Then Rule Detail offers these options of line_length:
        | option                  | control | value | default |
        | warning                 | number  | 90    | 120     |
        | error                   | number  | 150   | 200     |
        | ignores_urls            | switch  | false | false   |
        | excluded_lines_patterns | list    | []    | []      |
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 100   |
      Then the .swiftlint.yml is now:
        """yaml
        child_config: strict.yml
        line_length:
          warning: 100
          error: 150
        """

      Examples:
        | option                  | rejected  |
        | ignores_urls            | 3         |
        | ignores_urls            | 'true'    |
        | excluded_lines_patterns | [http, 3] |

    # SwiftLint would reject the new warning level too, for ignores_urls.
    Scenario: A change leaves out an option that isn't a switch, a number or a text as SwiftLint wants it
      Given the .swiftlint.yml:
        """yaml
        line_length:
          warning: 90
          error: 150
          ignores_urls: 3
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning | 100   |
      Then the .swiftlint.yml is now:
        """yaml
        line_length:
          warning: 100
          error: 150
        """

    Scenario: Changing one option copies the others from the parent_config
      Given the file team.yml:
        """yaml
        line_length:
          warning: 100
          error: 150
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
        """
      When the user saves these settings of line_length:
        | setting      | value |
        | ignores_urls | true  |
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        line_length:
          error: 150
          ignores_urls: true
          warning: 100
        """

    # Without them in the file, the rule would have the limits of team.yml again.
    Scenario: The limits of a parent_config, set to their defaults, are written
      Given the file team.yml:
        """yaml
        line_length:
          warning: 100
          error: 150
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning |       |
        | error   |       |
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        line_length:
          error: 200
          warning: 120
        """

    # Level by level: with a warning level alone, SwiftLint has no error level.
    Scenario: The one limit of a parent_config, set to its default, is written with the other
      Given the file team.yml:
        """yaml
        line_length: 100
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning |       |
        | error   | 200   |
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        line_length:
          error: 200
          warning: 120
        """

    # An empty block is enough to keep out what team.yml has.
    Scenario Outline: The last option in the file, set to its default, leaves an empty block
      Given the file team.yml:
        """yaml
        <rule>: <parent>
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        <rule>:
          <option>: <value>
        """
      And SwiftLint prints these options of <rule>:
        """yaml
        <rule>:
          <option>: <default>
        """
      When the user saves these settings of <rule>:
        | setting  | value |
        | <option> |       |
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        <rule>: {}
        """

      Examples:
        | rule                | parent          | option              | value | default |
        | trailing_whitespace | error           | ignores_empty_lines | true  | false   |
        | nesting             | {type_level: 4} | ignore_coding_keys  | true  | false   |

    Scenario Outline: A save keeps an entry that sets nothing, but keeps out what the parent_config has
      Given the file team.yml:
        """yaml
        line_length: [100, 150]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        line_length: <settings>
        """
      When the user turns on the opt-in rule empty_count
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        line_length: {}
        opt_in_rules:
          - empty_count
        """

      Examples:
        | settings |
        | {}       |
        | true     |

    Scenario: A new severity copies the options from the parent_config
      Given the file team.yml:
        """yaml
        trailing_whitespace:
          ignores_empty_lines: true
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      When the user sets the severity of trailing_whitespace to error
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        trailing_whitespace:
          ignores_empty_lines: true
          severity: error
        """

    Scenario: Turning a rule on leaves its settings to the parent_config
      Given the file team.yml:
        """yaml
        disabled_rules: [line_length]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        """
      When the user turns on the standard rule line_length
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        opt_in_rules:
          - line_length
        """

    Scenario: What a child_config has can't be changed in the .swiftlint.yml
      Given the file strict.yml:
        """yaml
        line_length: [80, 90]
        """
      And the .swiftlint.yml:
        """yaml
        child_config: strict.yml
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
        """
      When the user saves these settings of line_length:
        | setting      | value |
        | ignores_urls | true  |
      Then the app refuses, since strict.yml has the settings of line_length

    Scenario: Nor can its severity
      Given the file strict.yml:
        """yaml
        force_cast: warning
        """
      And the .swiftlint.yml:
        """yaml
        child_config: strict.yml
        """
      When the user sets the severity of force_cast to error
      Then the app refuses, since strict.yml has the settings of force_cast

  Rule: A save writes the options that differ from their default

    Scenario: An option set to its default leaves the file
      Given the .swiftlint.yml:
        """yaml
        indentation_width:
          indentation_width: 2
          include_comments: false
        opt_in_rules:
          - indentation_width
        """
      And SwiftLint prints these options of indentation_width:
        """yaml
        indentation_width:
          severity: warning
          indentation_width: 4
          include_comments: true
          include_compiler_directives: true
          include_multiline_strings: true
          include_multiline_conditions: false
        """
      When the user saves these settings of indentation_width:
        | setting                   | value |
        | indentation_width         | 4     |
        | include_multiline_strings | false |
      Then the .swiftlint.yml is now:
        """yaml
        indentation_width:
          include_comments: false
          include_multiline_strings: false
        opt_in_rules:
          - indentation_width
        """

    Scenario: Another option keeps the limits in a list
      Given the .swiftlint.yml:
        """yaml
        line_length: [100, 150]
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
        """
      When the user saves these settings of line_length:
        | setting      | value |
        | ignores_urls | true  |
      Then the .swiftlint.yml is now:
        """yaml
        line_length:
          error: 150
          ignores_urls: true
          warning: 100
        """

    Scenario: Limits in a list that are set to their defaults leave the file
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        line_length: [100, 150]
        """
      And SwiftLint prints these options of line_length:
        """yaml
        line_length:
          warning: 120
          error: 200
          ignores_urls: false
        """
      When the user saves these settings of line_length:
        | setting | value |
        | warning |       |
        | error   |       |
      Then the .swiftlint.yml is now:
        """yaml
        reporter: json
        """

    # Should the severity be there? It is SwiftLint's own for the rule. The app adds it when the file has nothing for the
    # rule yet.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/368
    @undecided
    Scenario: A rule's first option brings the default severity along
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        """
      And SwiftLint prints these options of trailing_whitespace:
        """yaml
        trailing_whitespace:
          severity: warning
          ignores_empty_lines: false
          ignores_comments: true
        """
      When the user saves these settings of trailing_whitespace:
        | setting             | value |
        | ignores_empty_lines | true  |
      Then the .swiftlint.yml is now:
        """yaml
        reporter: json
        trailing_whitespace:
          ignores_empty_lines: true
          severity: warning
        """

  # SwiftLint has the default error level when the file sets no level, and none when it sets a warning level alone.
  Rule: Beside a warning level, a rule has an error level only if the file sets one

    Scenario Outline: The file sets a warning level alone
      Given the .swiftlint.yml:
        """yaml
        function_body_length: <settings>
        """
      And SwiftLint prints these options of function_body_length:
        """yaml
        function_body_length:
          warning: 50
          error: 100
        """
      Then Rule Detail offers these options of function_body_length:
        | option  | control | value     | default |
        | warning | number  | <warning> | 50      |
        | error   | number  | none      | 100     |

      Examples:
        | settings      | warning |
        | {warning: 60} | 60      |
        | 60            | 60      |
        | [60]          | 60      |
        | {warning: 50} | 50      |

    Scenario: The file sets an error level alone
      Given the .swiftlint.yml:
        """yaml
        function_body_length:
          error: 80
        """
      And SwiftLint prints these options of function_body_length:
        """yaml
        function_body_length:
          warning: 50
          error: 100
        """
      Then Rule Detail offers these options of function_body_length:
        | option  | control | value | default |
        | warning | number  | 50    | 50      |
        | error   | number  | 80    | 100     |

    Scenario: A new warning level leaves the error level as it was
      Given the .swiftlint.yml:
        """yaml
        reporter: json
        """
      And SwiftLint prints these options of function_body_length:
        """yaml
        function_body_length:
          warning: 50
          error: 100
        """
      When the user saves these settings of function_body_length:
        | setting | value |
        | warning | 60    |
      Then the .swiftlint.yml is now:
        """yaml
        reporter: json
        function_body_length:
          error: 100
          warning: 60
        """

    Scenario: Another option leaves the error level in the file
      Given the .swiftlint.yml:
        """yaml
        function_parameter_count:
          warning: 6
          error: 8
        """
      And SwiftLint prints these options of function_parameter_count:
        """yaml
        function_parameter_count:
          warning: 5
          error: 8
          ignores_default_parameters: true
        """
      When the user saves these settings of function_parameter_count:
        | setting                    | value |
        | ignores_default_parameters | false |
      Then the .swiftlint.yml is now:
        """yaml
        function_parameter_count:
          warning: 6
          error: 8
          ignores_default_parameters: false
        """

    Scenario Outline: Another option doesn't bring an error level
      Given the .swiftlint.yml:
        """yaml
        function_parameter_count:
          warning: <warning>
        """
      And SwiftLint prints these options of function_parameter_count:
        """yaml
        function_parameter_count:
          warning: 5
          error: 8
          ignores_default_parameters: true
        """
      When the user saves these settings of function_parameter_count:
        | setting                    | value |
        | ignores_default_parameters | false |
      Then the .swiftlint.yml is now:
        """yaml
        function_parameter_count:
          warning: <warning>
          ignores_default_parameters: false
        """

      Examples:
        | warning |
        | 6       |
        | 5       |

    Scenario: The user takes the error level away, and gives it back
      Given the .swiftlint.yml:
        """yaml
        function_body_length:
          error: 80
        """
      And SwiftLint prints these options of function_body_length:
        """yaml
        function_body_length:
          warning: 50
          error: 100
        """
      When the user saves these settings of function_body_length:
        | setting | value |
        | error   | none  |
      Then the .swiftlint.yml is now:
        """yaml
        function_body_length:
          warning: 50
        """
      When the user saves these settings of function_body_length:
        | setting | value |
        | warning | 60    |
        | error   |       |
      Then the .swiftlint.yml is now:
        """yaml
        function_body_length:
          warning: 60
          error: 100
        """

  # missing_docs has lists of access levels under warning and error. The form offers warning alone, since SwiftLint prints
  # no error by default.
  Rule: Beside access levels under error, a rule has some under warning only if the file names them

    Scenario Outline: What the form shows under warning
      Given the .swiftlint.yml:
        """yaml
        missing_docs:
          <levels>
        opt_in_rules:
          - missing_docs
        """
      And SwiftLint prints these options of missing_docs:
        """yaml
        missing_docs:
          warning: [open, public]
          excludes_extensions: true
        """
      Then Rule Detail offers these options of missing_docs:
        | option              | control | value     | default        |
        | warning             | list    | <warning> | [open, public] |
        | excludes_extensions | switch  | true      | true           |

      Examples:
        | levels                                   | warning        |
        | error: [package]                         | []             |
        | error: package                           | []             |
        | {warning: [], error: [package]}          | []             |
        | {warning: [internal], error: [package]}  | [internal]     |
        | warning: []                              | [open, public] |
        | error: []                                | [open, public] |
        | {warning: ~, error: [package]}           | []             |
        # SwiftLint reads no level here.
        | error: [5]                               | [open, public] |

    Scenario: Levels under warning that are set to their default stay in the file
      Given the .swiftlint.yml:
        """yaml
        missing_docs:
          error: [package]
          warning: [open, public, internal]
        opt_in_rules:
          - missing_docs
        """
      And SwiftLint prints these options of missing_docs:
        """yaml
        missing_docs:
          warning: [open, public]
          excludes_extensions: true
        """
      When the user saves these settings of missing_docs:
        | setting | value          |
        | warning | [open, public] |
      Then the .swiftlint.yml is now:
        """yaml
        missing_docs:
          error:
            - package
          warning:
            - open
            - public
        opt_in_rules:
          - missing_docs
        """

    Scenario: The default levels under warning, where the file had none
      Given the .swiftlint.yml:
        """yaml
        missing_docs:
          error: [package]
        opt_in_rules:
          - missing_docs
        """
      And SwiftLint prints these options of missing_docs:
        """yaml
        missing_docs:
          warning: [open, public]
          excludes_extensions: true
        """
      When the user saves these settings of missing_docs:
        | setting | value |
        | warning |       |
      Then the .swiftlint.yml is now:
        """yaml
        missing_docs:
          error:
            - package
          warning:
            - open
            - public
        opt_in_rules:
          - missing_docs
        """

    # With a level in both lists, SwiftLint would ignore all of the rule's settings.
    Scenario: The default levels under warning, but for the one under error
      Given the .swiftlint.yml:
        """yaml
        missing_docs:
          warning: [internal]
          error: [open]
        opt_in_rules:
          - missing_docs
        """
      And SwiftLint prints these options of missing_docs:
        """yaml
        missing_docs:
          warning: [open, public]
          excludes_extensions: true
        """
      When the user saves these settings of missing_docs:
        | setting | value |
        | warning |       |
      Then the .swiftlint.yml is now:
        """yaml
        missing_docs:
          error:
            - open
          warning:
            - public
        opt_in_rules:
          - missing_docs
        """

    Scenario Outline: Taking out a level that is there twice
      Given the .swiftlint.yml:
        """yaml
        missing_docs:
          warning: <before>
          error: [open]
        opt_in_rules:
          - missing_docs
        """
      And SwiftLint prints these options of missing_docs:
        """yaml
        missing_docs:
          warning: [open, public]
          excludes_extensions: true
        """
      When the user saves these settings of missing_docs:
        | setting | value   |
        | warning | <after> |
      Then the .swiftlint.yml is now:
        """yaml
        missing_docs:
          error:
            - open
          warning:
            - <level>
        opt_in_rules:
          - missing_docs
        """

      Examples:
        | before               | after      | level    |
        | [open, public]       | [public]   | public   |
        | [internal, internal] | [internal] | internal |

    # Without the empty block, SwiftLint would take what team.yml has: no levels under warning.
    Scenario: The default levels under warning, where a parent_config has some under error
      Given the file team.yml:
        """yaml
        missing_docs:
          error: [package]
        """
      And the .swiftlint.yml:
        """yaml
        parent_config: team.yml
        missing_docs:
          warning: [internal]
        opt_in_rules:
          - missing_docs
        """
      And SwiftLint prints these options of missing_docs:
        """yaml
        missing_docs:
          warning: [open, public]
          excludes_extensions: true
        """
      When the user saves these settings of missing_docs:
        | setting | value |
        | warning |       |
      Then the .swiftlint.yml is now:
        """yaml
        parent_config: team.yml
        missing_docs: {}
        opt_in_rules:
          - missing_docs
        """

    Scenario: Another option leaves the rule without levels under warning
      Given the .swiftlint.yml:
        """yaml
        missing_docs:
          error: [package]
        opt_in_rules:
          - missing_docs
        """
      And SwiftLint prints these options of missing_docs:
        """yaml
        missing_docs:
          warning: [open, public]
          excludes_extensions: true
        """
      When the user saves these settings of missing_docs:
        | setting             | value |
        | excludes_extensions | false |
      Then the .swiftlint.yml is now:
        """yaml
        missing_docs:
          error:
            - package
          excludes_extensions: false
        opt_in_rules:
          - missing_docs
        """

  Rule: A list is saved whole, once an entry is added or removed

    Scenario: A list of texts
      Given the .swiftlint.yml:
        """yaml
        private_unit_test:
          severity: error
        """
      And SwiftLint prints these options of private_unit_test:
        """yaml
        private_unit_test:
          severity: warning
          test_parent_classes: ["QuickSpec", "XCTestCase"]
        """
      When the user saves these settings of private_unit_test:
        | setting             | value                               |
        | test_parent_classes | [QuickSpec, XCTestCase, MyTestCase] |
      Then the .swiftlint.yml is now:
        """yaml
        private_unit_test:
          severity: error
          test_parent_classes:
            - QuickSpec
            - XCTestCase
            - MyTestCase
        """

    Scenario: A list of numbers
      Given the .swiftlint.yml:
        """yaml
        opt_in_rules:
          - no_magic_numbers
        no_magic_numbers:
          allowed_numbers:
            - 0
            - 1
            - 2
        """
      And SwiftLint prints these options of no_magic_numbers:
        """yaml
        no_magic_numbers:
          severity: warning
          test_parent_classes: ["QuickSpec", "XCTestCase"]
          allowed_numbers: [0.0, 1.0, 100.0]
        """
      When the user saves these settings of no_magic_numbers:
        | setting         | value         |
        | allowed_numbers | [0, 1, 2, 60] |
      Then the .swiftlint.yml is now:
        """yaml
        opt_in_rules:
          - no_magic_numbers
        no_magic_numbers:
          allowed_numbers:
            - 0
            - 1
            - 2
            - 60
        """

    Scenario: The first number beside the default ones
      Given the .swiftlint.yml:
        """yaml
        no_magic_numbers:
          severity: error
        """
      And SwiftLint prints these options of no_magic_numbers:
        """yaml
        no_magic_numbers:
          severity: warning
          allowed_numbers: [0.0, 1.0, 100.0]
        """
      When the user saves these settings of no_magic_numbers:
        | setting         | value                  |
        | allowed_numbers | [0.0, 1.0, 100.0, 0.5] |
      Then the .swiftlint.yml is now:
        """yaml
        no_magic_numbers:
          allowed_numbers:
            - 0.0
            - 1.0
            - 100.0
            - 0.5
          severity: error
        """

    # SwiftLint takes a text for a number to be a mistake, and then ignores all the rule's settings. The app wrote them
    # once: https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/309
    Scenario: A list of numbers that were saved as texts
      Given the .swiftlint.yml:
        """yaml
        no_magic_numbers:
          allowed_numbers:
            - '0.0'
            - '60'
        """
      And SwiftLint prints these options of no_magic_numbers:
        """yaml
        no_magic_numbers:
          allowed_numbers: [0.0, 1.0, 100.0]
        """
      When the user saves these settings of no_magic_numbers:
        | setting         | value         |
        | allowed_numbers | [0.0, 60, 90] |
      Then the .swiftlint.yml is now:
        """yaml
        no_magic_numbers:
          allowed_numbers:
            - 0.0
            - 60
            - 90
        """

    Scenario: A list of lists
      Given the .swiftlint.yml:
        """yaml
        file_types_order:
          order:
            - main_type
            - [extension, supporting_type]
        """
      And SwiftLint prints these options of file_types_order:
        """yaml
        file_types_order:
          severity: warning
          order: [[supporting_type], [main_type], [extension], [preview_provider], [library_content_provider]]
        """
      Then Rule Detail offers these options of file_types_order:
        | option | control | value                                     | default                                                                                       |
        | order  | list    | [main_type, [extension, supporting_type]] | [[supporting_type], [main_type], [extension], [preview_provider], [library_content_provider]] |
      When the user saves these settings of file_types_order:
        | setting | value                                                                                   |
        | order   | [main_type, [extension, supporting_type], [preview_provider, library_content_provider]] |
      Then the .swiftlint.yml is now:
        """yaml
        file_types_order:
          order:
            - main_type
            - - extension
              - supporting_type
            - - preview_provider
              - library_content_provider
        """

    Scenario: A list of texts that look like numbers
      Given the .swiftlint.yml:
        """yaml
        invisible_character:
          severity: warning
        """
      And SwiftLint prints these options of invisible_character:
        """yaml
        invisible_character:
          severity: error
          additional_code_points: []
        """
      When the user saves these settings of invisible_character:
        | setting                | value  |
        | additional_code_points | [2060] |
      Then the .swiftlint.yml is now:
        """yaml
        invisible_character:
          additional_code_points:
            - '2060'
          severity: warning
        """

    Scenario: A single value is a list of one
      Given the .swiftlint.yml:
        """yaml
        final_test_case:
          test_parent_classes: MyTestCase
        """
      And SwiftLint prints these options of final_test_case:
        """yaml
        final_test_case:
          severity: warning
          test_parent_classes: ["QuickSpec", "XCTestCase"]
        """
      Then Rule Detail offers these options of final_test_case:
        | option              | control | value        | default                 |
        | test_parent_classes | list    | [MyTestCase] | [QuickSpec, XCTestCase] |
      When the user saves these settings of final_test_case:
        | setting             | value                      |
        | test_parent_classes | [MyTestCase, YourTestCase] |
      Then the .swiftlint.yml is now:
        """yaml
        final_test_case:
          test_parent_classes:
            - MyTestCase
            - YourTestCase
        """

    # SwiftLint rejects the number here: it wants texts.
    Scenario: A list of texts with a number the user wrote
      Given the .swiftlint.yml:
        """yaml
        invisible_character:
          additional_code_points: [2060]
        """
      And SwiftLint prints these options of invisible_character:
        """yaml
        invisible_character:
          severity: error
          additional_code_points: []
        """
      When the user saves these settings of invisible_character:
        | setting                | value        |
        | additional_code_points | [2060, 200E] |
      Then the .swiftlint.yml is now:
        """yaml
        invisible_character:
          additional_code_points:
            - '2060'
            - 200E
        """

    # The user can't add one here, only in the file.
    Scenario: A list of ranges
      Given the .swiftlint.yml:
        """yaml
        number_separator:
          exclude_ranges:
            - min: 1.0
              max: 5.0
            - min: 1000.0
              max: 2500.5
        """
      And SwiftLint prints these options of number_separator:
        """yaml
        number_separator:
          severity: warning
          minimum_length: 0
          exclude_ranges: []
        """
      When the user saves these settings of number_separator:
        | setting        | value                        |
        | exclude_ranges | [{max: 2500.5, min: 1000.0}] |
      Then the .swiftlint.yml is now:
        """yaml
        number_separator:
          exclude_ranges:
            - max: 2500.5
              min: 1000.0
        """
