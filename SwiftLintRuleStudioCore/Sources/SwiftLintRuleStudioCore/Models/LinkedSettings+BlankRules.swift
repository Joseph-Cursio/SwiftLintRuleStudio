//
//  LinkedSettings+BlankRules.swift
//  SwiftLintRuleStudio
//
//  The rules for which a key without a value, or with one SwiftLint can't read, is a setting
//

import Yams

extension LinkedSettings {
    /// The rules that SwiftLint gives their default settings where a config has `line_length:` with nothing after it,
    /// or `true` or `false`, whatever a config before it sets. For any other rule it says the settings are invalid
    /// and keeps the earlier ones. Which it does depends on how each rule reads its settings. As of SwiftLint 0.65.1;
    /// `LinkedSettingsAgreementTests` compares it with the one the app is built with.
    static let rulesTakingNothing: Set<String> = [
        "attributes", "balanced_xctest_lifecycle", "blanket_disable_command", "collection_alignment", "colon",
        "computed_accessors_order", "conditional_returns_on_newline", "cyclomatic_complexity",
        "discouraged_default_parameter", "discouraged_direct_init", "discouraged_object_literal", "empty_count",
        "empty_xctest_method", "explicit_init", "explicit_type_interface", "file_length", "file_name",
        "file_name_no_space", "file_types_order", "final_test_case", "for_where", "force_unwrapping",
        "function_default_parameter_at_end", "function_name_whitespace", "function_parameter_count",
        "implicit_optional_initialization", "implicit_return", "implicitly_unwrapped_optional",
        "inclusive_language", "incompatible_concurrency_annotation", "indentation_width", "invisible_character",
        "large_tuple", "legacy_objc_type", "line_length", "modifier_order", "multiline_arguments",
        "multiline_call_arguments", "multiline_parameters", "no_empty_block", "no_magic_numbers",
        "non_optional_string_data_conversion", "non_overridable_class_declaration", "number_separator",
        "object_literal", "opening_brace", "operator_usage_whitespace", "optional_data_string_conversion",
        "overridden_super_call", "prefer_key_path", "prefixed_toplevel_constant", "private_outlet",
        "private_over_fileprivate", "private_unit_test", "prohibited_super_call", "redundant_discardable_let",
        "redundant_self", "redundant_sendable", "redundant_type_annotation", "redundant_void_return",
        "self_binding", "shorthand_argument", "single_test_class", "sorted_imports", "statement_position",
        "switch_case_alignment", "test_case_accessibility", "todo", "trailing_closure", "trailing_comma",
        "trailing_whitespace", "type_body_length", "type_contents_order", "unneeded_override",
        "unowned_variable_capture", "unused_declaration", "unused_import", "unused_optional_binding",
        "unused_parameter", "variable_shadowing", "vertical_whitespace", "vertical_whitespace_between_cases",
        "vertical_whitespace_closing_braces", "xct_specific_matcher",
    ]

    /// The others for which `identifier_name: {}` does the same.
    static let rulesTakingAnEmptyBlock: Set<String> = [
        "closure_body_length", "deployment_target", "enum_case_associated_values_count", "expiring_todo",
        "file_header", "function_body_length", "generic_type_name", "identifier_name", "missing_docs", "nesting",
        "required_enum_case", "type_name",
    ]

    /// Those of ``rulesTakingNothing`` for which text, as in `line_length: abc`, does the same.
    static let rulesTakingText: Set<String> = [
        "cyclomatic_complexity", "file_length", "function_parameter_count", "large_tuple", "line_length",
        "type_body_length",
    ]

    /// The rules that SwiftLint gives their default settings for what `nodes`, the values the engine doesn't model,
    /// hold for them: nothing, a decimal number, a list with something else than levels in it, or for some of them
    /// text. An empty list says nothing.
    static func emptyRules(in nodes: [String: Node]) -> Set<String> {
        Set(nodes.compactMap { key, node in
            let ruleId = RuleSwitches.canonical(key)
            guard rulesTakingNothing.contains(ruleId), node.sequence?.isEmpty != true else { return nil }
            let isText = (try? YAMLConfigurationEngine.nodeToAny(node)) is String
            return isText && !rulesTakingText.contains(ruleId) ? nil : ruleId
        })
    }

    /// Whether SwiftLint gives `ruleId` its default settings where `config` has an entry for it that sets nothing:
    /// `true`, `false` or `{}`. For any other rule, it keeps what an earlier config sets.
    static func countsWithoutSettings(_ ruleId: String, in config: YAMLConfig) -> Bool {
        let name = RuleSwitches.canonical(ruleId)
        return rulesTakingNothing.contains(name) || rulesTakingAnEmptyBlock.contains(name)
            && config.emptyBlockRules.contains { RuleSwitches.canonical($0) == name }
    }
}
