//
//  RuleOptionForm.swift
//  SwiftLintRuleStudio
//
//  What SwiftLint takes for each option of its rules
//

/// What SwiftLint takes for an option. With anything else there, it rejects all of the rule's settings.
enum RuleOptionForm {
    case flag
    case number
    case text
    /// A list of texts, or one on its own. So it is for every list here.
    case texts
    case name(Set<String>)
    case names(Set<String>)
    /// A list with names, or lists of names, in it.
    case groups(Set<String>)
    case decimals
    /// Regular expressions, one or a list.
    case patterns
    /// Characters by their hexadecimal numbers, one or a list.
    case codePoints
    case severity
    /// A severity or `off`. What isn't text is ignored.
    case severityOrOff
    /// A warning level, a list of it and the error level, or a block with them.
    case levels
    /// Blocks with a `min` and a `max`, one or a list. Neither can be a whole number.
    case ranges
    /// Blocks with a `module` and its `allowed_transitive_imports`, one or a list.
    case transitiveImports
    /// A block with an `opening` and a `closing`.
    case delimiters

    /// What SwiftLint takes for `option` of `ruleId`, a rule by its current name. Nil for one it doesn't know, which
    /// it ignores, and for the rules of which it reads the block as a whole: see ``RuleOptionValues``.
    ///
    /// As of SwiftLint 0.65.1. `RuleOptionsAgreementTests` compares this with the one the app is built with.
    static func of(_ option: String, in ruleId: String) -> Self? {
        if let form = otherOptions[ruleId]?[option] { return form }
        if flagOptions[ruleId]?.contains(option) == true { return .flag }
        if listOptions[ruleId]?.contains(option) == true { return .texts }
        if numberOptions[ruleId]?.contains(option) == true { return .number }
        if textOptions[ruleId]?.contains(option) == true { return .text }
        let isLevel = option == RuleParameterValues.warningLevel || option == RuleParameterValues.errorLevel
        let hasLevels = LinkedSettings.rulesTakingText.contains(ruleId)
            || LinkedSettings.rulesTakingLevelsOrABlock.contains(ruleId)
        return isLevel && hasLevels ? .number : nil
    }

    /// The options that have a form, by the rule.
    static var knownOptions: [String: Set<String>] {
        [flagOptions, listOptions, numberOptions, textOptions, otherOptions.mapValues { Set($0.keys) }]
            .reduce(into: [:]) { $0.merge($1) { $0.union($1) } }
    }

    static let accessLevels: Set<String> = ["private", "fileprivate", "internal", "package", "public", "open"]

    private static let otherOptions: [String: [String: Self]] = [
        "computed_accessors_order": ["order": .name(["get_set", "set_get"])],
        "discouraged_default_parameter": ["disallowed_access_levels": .names(accessLevels)],
        "expiring_todo": [
            "approaching_expiry_severity": .severity, "bad_formatting_severity": .severity,
            "date_delimiters": .delimiters, "expired_severity": .severity,
        ],
        "explicit_type_interface": ["excluded": .names(["instance", "local", "static", "class"])],
        "file_name": ["excluded_paths": .patterns],
        "file_types_order": [
            "order": .groups([
                "supporting_type", "main_type", "extension", "preview_provider", "library_content_provider",
            ]),
        ],
        "function_name_whitespace": [
            "generic_spacing": .name(["no_space", "leading_space", "trailing_space", "leading_trailing_space"]),
        ],
        "generic_type_name": [
            "max_length": .levels, "min_length": .levels, "unallowed_symbols_severity": .severity,
            "validates_start_with_lowercase": .severityOrOff,
        ],
        "implicit_optional_initialization": ["style": .name(["always", "never"])],
        "implicit_return": [
            "included": .names(["closure", "function", "getter", "subscript", "initializer"]),
        ],
        "implicitly_unwrapped_optional": [
            "mode": .name(["all", "all_except_iboutlets", "weak_except_iboutlets"]),
        ],
        "invisible_character": ["additional_code_points": .codePoints],
        "modifier_order": [
            "preferred_modifier_order": .names([
                "override", "acl", "setterACL", "owned", "mutators", "final", "typeMethods", "required",
                "convenience", "lazy", "dynamic", "isolation",
            ]),
        ],
        "multiline_arguments": ["first_argument_location": .name(["any_line", "same_line", "next_line"])],
        "nesting": ["function_level": .levels, "type_level": .levels],
        "no_empty_block": [
            "disabled_block_types": .names([
                "function_bodies", "initializer_bodies", "statement_blocks", "closure_blocks",
            ]),
        ],
        "no_magic_numbers": ["allowed_numbers": .decimals],
        "non_overridable_class_declaration": ["final_class_modifier": .name(["final class", "static"])],
        "number_separator": ["exclude_ranges": .ranges],
        "sorted_imports": ["grouping": .name(["attributes", "names"])],
        "statement_position": ["statement_mode": .name(["default", "uncuddled_else"])],
        "todo": ["only": .names(["TODO", "FIXME"])],
        "type_body_length": [
            "excluded_types": .names(["actor", "class", "enum", "extension", "protocol", "struct"]),
        ],
        "type_contents_order": [
            "order": .groups([
                "case", "type_alias", "associated_type", "subtype", "type_property", "instance_property",
                "ib_outlet", "ib_inspectable", "initializer", "type_method", "view_life_cycle_method", "ib_action",
                "other_method", "subscript", "deinitializer", "ib_segue_action",
            ]),
        ],
        "unused_import": ["allowed_transitive_imports": .transitiveImports],
        "vertical_whitespace_between_cases": ["separation": .name(["always", "never"])],
        "xct_specific_matcher": ["matchers": .names(["one-argument-asserts", "two-argument-asserts"])],
    ]

    private static let flagOptions: [String: Set<String>] = [
        "attributes": ["attributes_with_arguments_always_on_line_above"],
        "collection_alignment": ["align_colons"],
        "colon": ["apply_to_dictionaries", "flexible_right_spacing"],
        "conditional_returns_on_newline": ["if_only"],
        "cyclomatic_complexity": ["ignores_case_statements"],
        "discouraged_object_literal": ["color_literal", "image_literal"],
        "empty_count": ["only_after_dot"],
        "explicit_init": ["include_bare_init"],
        "explicit_type_interface": ["allow_redundancy"],
        "file_length": ["ignore_comment_only_lines"],
        "file_name": ["require_fully_qualified_names"],
        "for_where": ["allow_for_as_filter"],
        "function_default_parameter_at_end": ["ignore_first_isolation_inheritance_parameter"],
        "function_parameter_count": ["ignores_default_parameters"],
        "indentation_width": [
            "include_comments", "include_compiler_directives", "include_multiline_conditions",
            "include_multiline_strings",
        ],
        "large_tuple": ["ignore_regex"],
        "line_length": [
            "ignores_comments", "ignores_function_declarations", "ignores_interpolated_strings",
            "ignores_multiline_strings", "ignores_regex_literals", "ignores_urls",
        ],
        "multiline_arguments": ["only_enforce_after_first_closure_on_first_line"],
        "multiline_call_arguments": ["allows_single_line"],
        "multiline_parameters": ["allows_single_line"],
        "nesting": [
            "always_allow_one_type_in_functions", "check_nesting_in_closures_and_statements", "ignore_coding_keys",
            "ignore_typealiases_and_associatedtypes",
        ],
        "no_empty_block": ["allow_compact_empty_blocks"],
        "non_optional_string_data_conversion": ["include_variables"],
        "object_literal": ["color_literal", "image_literal"],
        "opening_brace": [
            "ignore_multiline_function_signatures", "ignore_multiline_statement_conditions",
            "ignore_multiline_type_headers",
        ],
        "operator_usage_whitespace": ["skip_aligned_constants"],
        "optional_data_string_conversion": ["allow_implicit_init", "include_implicit_init"],
        "prefer_key_path": ["ignore_identity_closures", "restrict_to_standard_functions"],
        "prefixed_toplevel_constant": ["only_private"],
        "private_outlet": ["allow_private_set"],
        "private_over_fileprivate": ["validate_extensions"],
        "redundant_discardable_let": ["ignore_swiftui_view_bodies"],
        "redundant_self": ["keep_in_initializers", "only_in_closures"],
        "redundant_type_annotation": ["consider_default_literal_types_redundant", "ignore_properties"],
        "redundant_void_return": ["include_closures"],
        "shorthand_argument": ["always_disallow_member_access", "always_disallow_more_than_one"],
        "switch_case_alignment": ["ignore_one_liners", "indented_cases"],
        "trailing_closure": ["only_single_muted_parameter"],
        "trailing_comma": ["mandatory_comma"],
        "trailing_whitespace": ["ignores_comments", "ignores_empty_lines", "ignores_literals"],
        "type_name": ["validate_protocols"],
        "unneeded_override": ["affect_initializers"],
        "unowned_variable_capture": ["allow_explicit_unsafe_unowned"],
        "unused_declaration": ["include_public_and_open"],
        "unused_import": ["require_explicit_imports"],
        "unused_optional_binding": ["ignore_optional_try"],
        "unused_parameter": ["allow_underscore_prefixed_names"],
        "variable_shadowing": ["ignore_parameters"],
        "vertical_whitespace_closing_braces": ["only_enforce_before_trivial_lines"],
    ]

    private static let listOptions: [String: Set<String>] = [
        "attributes": ["always_on_line_above", "always_on_same_line"],
        "balanced_xctest_lifecycle": ["test_parent_classes"],
        "blanket_disable_command": ["allowed_rules", "always_blanket_disable"],
        "discouraged_direct_init": ["types"],
        "empty_xctest_method": ["test_parent_classes"],
        "file_name": ["excluded"],
        "file_name_no_space": ["excluded"],
        "final_test_case": ["test_parent_classes"],
        "force_unwrapping": ["ignored_literal_argument_functions"],
        "identifier_name": ["additional_operators"],
        "implicit_optional_initialization": ["ignore_attributes"],
        "inclusive_language": ["additional_terms", "override_allowed_terms", "override_terms"],
        "incompatible_concurrency_annotation": ["global_actors"],
        "legacy_objc_type": ["allowed_types"],
        "line_length": ["excluded_lines_patterns"],
        "no_magic_numbers": ["test_parent_classes"],
        "operator_usage_whitespace": ["allowed_no_space_operators"],
        "overridden_super_call": ["excluded", "included"],
        "private_unit_test": ["test_parent_classes"],
        "prohibited_super_call": ["excluded", "included"],
        "redundant_sendable": ["global_actors"],
        "redundant_type_annotation": ["ignore_attributes"],
        "single_test_class": ["test_parent_classes"],
        "test_case_accessibility": ["allowed_prefixes", "test_parent_classes"],
        "unneeded_override": ["excluded_methods"],
        "unused_declaration": ["related_usrs_to_skip"],
        "unused_import": ["always_keep_imports"],
    ]

    private static let numberOptions: [String: Set<String>] = [
        "expiring_todo": ["approaching_expiry_threshold"],
        "indentation_width": ["indentation_width"],
        "multiline_call_arguments": ["max_number_of_single_line_parameters"],
        "multiline_parameters": ["max_number_of_single_line_parameters"],
        "number_separator": ["minimum_fraction_length", "minimum_length"],
        "operator_usage_whitespace": ["lines_look_around"],
        "shorthand_argument": ["allow_until_line_after_opening_brace"],
        "vertical_whitespace": ["max_empty_lines"],
    ]

    private static let textOptions: [String: Set<String>] = [
        "expiring_todo": ["date_format", "date_separator"],
        "file_name": ["nested_type_separator", "prefix_pattern", "suffix_pattern"],
        "self_binding": ["bind_identifier"],
    ]
}
