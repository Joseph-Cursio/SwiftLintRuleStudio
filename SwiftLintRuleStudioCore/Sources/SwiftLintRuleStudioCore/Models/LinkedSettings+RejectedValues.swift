//
//  LinkedSettings+RejectedValues.swift
//  SwiftLintRuleStudio
//
//  Which values SwiftLint rejects for a rule, so that it keeps what an earlier config sets
//

extension LinkedSettings {
    /// The rules that have a severity and no other option. A number, or a block without a severity, isn't a setting for
    /// them. As of SwiftLint 0.65.1; `RejectedRuleSettingsAgreementTests` compares them with the one the app is built
    /// with.
    static let rulesTakingOnlyASeverity: Set<String> = [
        "accessibility_label_for_image", "accessibility_trait_for_button",
        "anonymous_argument_in_multiline_closure", "array_init", "async_without_await",
        "attribute_name_spacing", "block_based_kvo", "capture_variable", "class_delegate_protocol",
        "closing_brace", "closure_end_indentation", "closure_parameter_position", "closure_spacing", "comma",
        "comma_inheritance", "comment_spacing", "compiler_protocol_init", "contains_over_filter_count",
        "contains_over_filter_is_empty", "contains_over_first_not_nil", "contains_over_range_nil_comparison",
        "contrasted_opening_brace", "control_statement", "convenience_type", "direct_return",
        "discarded_notification_center_observer", "discouraged_assert", "discouraged_none_name",
        "discouraged_optional_boolean", "discouraged_optional_collection", "duplicate_conditions",
        "duplicate_enum_cases", "duplicate_imports", "duplicated_key_in_dictionary_literal", "dynamic_inline",
        "empty_collection_literal", "empty_enum_arguments", "empty_parameters",
        "empty_parentheses_with_trailing_closure", "empty_string", "explicit_acl", "explicit_enum_raw_value",
        "explicit_self", "explicit_top_level_acl", "extension_access_modifier", "fallthrough",
        "fatal_error_message", "first_where", "flatmap_over_map_reduce", "force_cast", "force_try",
        "ibinspectable_in_extension", "identical_operands", "implicit_getter", "invalid_swiftlint_command",
        "is_disjoint", "joined_default_parameter", "last_where", "leading_whitespace",
        "legacy_cggeometry_functions", "legacy_constant", "legacy_constructor", "legacy_hashing",
        "legacy_multiple", "legacy_nsgeometry_functions", "legacy_random", "legacy_swiftui_aspect_ratio",
        "legacy_uigraphics_function", "let_var_whitespace", "literal_expression_end_indentation", "local_doc_comment",
        "lower_acl_than_parent", "mark", "multiline_arguments_brackets", "multiline_function_chains",
        "multiline_literal_brackets", "multiline_parameters_brackets",
        "multiple_closures_with_trailing_closure", "nimble_operator", "no_extension_access_modifier",
        "no_fallthrough_only", "no_grouping_extension", "no_space_in_method_call",
        "notification_center_detachment", "ns_number_init_as_function_reference", "nslocalizedstring_key",
        "nslocalizedstring_require_bundle", "nsobject_prefer_isequal", "one_declaration_per_file",
        "optional_enum_case_matching", "orphaned_doc_comment", "override_in_extension",
        "pattern_matching_keywords", "period_spacing", "prefer_asset_symbols", "prefer_condition_list",
        "prefer_nimble", "prefer_self_in_static_references", "prefer_self_type_over_type_of_self",
        "prefer_type_checking", "prefer_zero_over_explicit_init", "private_action", "private_subject",
        "private_swiftui_state", "prohibited_interface_builder", "protocol_property_accessors_order",
        "quick_discouraged_call", "quick_discouraged_focused_test", "quick_discouraged_pending_test",
        "raw_value_for_camel_cased_codable_enum", "reduce_boolean", "reduce_into", "redundant_final",
        "redundant_nil_coalescing", "redundant_objc_attribute", "redundant_set_access_control",
        "redundant_string_enum_value", "required_deinit", "return_arrow_whitespace",
        "return_value_from_void_function", "self_in_property_initialization", "shorthand_operator",
        "shorthand_optional_binding", "sorted_enum_cases", "sorted_first_last", "static_operator",
        "static_over_final_class", "strict_fileprivate", "strong_iboutlet", "superfluous_disable_command",
        "superfluous_else", "switch_case_on_newline", "syntactic_sugar", "toggle_bool", "trailing_newline",
        "trailing_semicolon", "typesafe_array_init", "unavailable_condition", "unavailable_function",
        "unhandled_throwing_task", "unneeded_break_in_switch", "unneeded_escaping",
        "unneeded_parentheses_in_closure_argument", "unneeded_synthesized_initializer",
        "unneeded_throws_rethrows", "untyped_error_in_catch", "unused_closure_parameter",
        "unused_control_flow_label", "unused_enumerated", "unused_setter_value", "valid_ibinspectable",
        "vertical_parameter_alignment", "vertical_parameter_alignment_on_call",
        "vertical_whitespace_opening_braces", "void_function_in_ternary", "void_return", "weak_delegate",
        "xctfail_message", "yoda_condition",
    ]

    /// Those of ``rulesTakingAnEmptyBlock`` that take a number, or a list of numbers, for their levels. None of them
    /// takes a severity on its own.
    static let rulesTakingLevelsOrABlock: Set<String> = [
        "closure_body_length", "enum_case_associated_values_count", "function_body_length",
    ]

    /// The rules that take a block whatever its `severity` is, since they have no such option.
    static let rulesIgnoringASeverityInABlock = rulesTakingText.union(rulesTakingAnEmptyBlock)
        .subtracting(RuleOptionValues.rulesReadingEveryKey)

    /// Whether `ruleId` is one of SwiftLint's own, for which these lists say what it takes.
    static func isListed(_ ruleId: String) -> Bool {
        let name = RuleSwitches.canonical(ruleId)
        return rulesTakingOnlyASeverity.contains(name) || rulesTakingNothing.contains(name)
            || rulesTakingAnEmptyBlock.contains(name)
    }

    /// How a file writes a rule's settings.
    private enum Form {
        case severity
        /// A number, or a list of them.
        case levels
        case block
    }

    /// Whether `settings`, which `config` has for `ruleId`, are settings to SwiftLint. When it rejects the value, it
    /// says so and keeps those of an earlier config. A rule that isn't among SwiftLint's own takes any.
    ///
    /// In a block, SwiftLint takes all of the options or none: see ``RuleOptionValues``.
    static func takes(_ settings: RuleConfiguration, for ruleId: String, in config: YAMLConfig) -> Bool {
        let name = RuleSwitches.canonical(ruleId)
        func isAmong(_ keys: some Sequence<String>) -> Bool { keys.contains { RuleSwitches.canonical($0) == name } }

        guard readsEveryKey(ofBlockFor: name, severity: settings.severity, in: config) else { return false }
        let hasUnreadSeverity = isAmong(config.unreadSeverityRules)
        if hasUnreadSeverity, !rulesIgnoringASeverityInABlock.contains(name) { return false }
        guard settings.severity != nil || settings.parameters?.isEmpty == false else {
            return hasUnreadSeverity || countsWithoutSettings(name, in: config)
        }
        let isScalar = isAmong(config.scalarShorthandRules)
        switch form(of: settings, isInRules: isAmong(config.rules.keys), isScalar: isScalar) {
        case .severity:
            return !rulesTakingAnEmptyBlock.contains(name)

        case .levels:
            return !rulesTakingOnlyASeverity.contains(name)
                && (!rulesTakingAnEmptyBlock.contains(name) || rulesTakingLevelsOrABlock.contains(name))

        case .block:
            if rulesTakingOnlyASeverity.contains(name) {
                // What a merge key (`<<: *base`) brings in isn't read here. It can have a severity.
                return settings.severity != nil || settings.parameters?["<<"] != nil
            }
            return RuleOptionValues(settings.parameters ?? [:], of: name).areTaken
        }
    }

    /// Whether SwiftLint takes the `enabled` and the severity that the block of `name` has. Only the
    /// ``RuleOptionValues/rulesReadingEveryKey`` can reject it for those.
    private static func readsEveryKey(ofBlockFor name: String, severity: Severity?, in config: YAMLConfig) -> Bool {
        let isOn = config.writtenSwitches[name]?.value
        return (isOn == nil || name == "file_header" && isOn is String)
            && (severity == nil || RuleOptionValues.canHaveSeverity(name))
    }

    /// The engine has a number as a block with a warning level, and leaves a severity or a list out of its rules.
    private static func form(of settings: RuleConfiguration, isInRules: Bool, isScalar: Bool) -> Form {
        guard isInRules else { return settings.severity == nil ? .levels : .severity }
        let hasOnlyAWarningLevel = settings.severity == nil
            && settings.parameters.map { Set($0.keys) } == [RuleParameterValues.warningLevel]
        return isScalar && hasOnlyAWarningLevel ? .levels : .block
    }
}
