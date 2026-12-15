//
//  RuleListsAgreementCases.swift
//  SwiftLintInProcessBackendTests
//
//  The configs RuleListsSwiftLintAgreementTests checks against the linked SwiftLint, each
//  with what SwiftLint should make of it.
//

import Testing

/// The configs the suite checks, each with what SwiftLint should make of it.
enum RuleListsAgreementCases {
    /// The rules SwiftLint runs once the file is repaired. Pins each case to known ids, so a
    /// list both sides misread the same way can't make the comparisons agree vacuously.
    enum ExpectedRules: Sendable {
        /// Only mode: exactly these.
        case exactly(Set<String>)
        /// Default mode: at least these on, and these off.
        case defaultMode(enabled: Set<String>, disabled: Set<String>)

        var ids: Set<String> {
            switch self {
            case let .exactly(ids): ids
            case let .defaultMode(enabled, disabled): enabled.union(disabled)
            }
        }
    }

    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let yaml: String
        /// Whether SwiftLint rejects the file as written.
        let rejected: Bool
        let expected: ExpectedRules
        var included: [String] = []
        var excluded: [String] = []
        var strict = false
        /// Rule settings the repaired file must still carry: a fragment of each rule's
        /// settings as SwiftLint reads them.
        var settings: [String: String] = [:]

        var testDescription: String { name }
    }

    static let all: [Case] = [
        Case(
            name: "#83 (trimmed): rules duplicated across only_rules, opt_in_rules and analyzer_rules",
            yaml: """
                excluded:
                  - .build
                included:
                  - Sources
                  - Tests
                # If true, SwiftLint will treat all warnings as errors.
                strict: true
                only_rules:
                  - trailing_comma
                  - vertical_whitespace
                  - non_overridable_class_declaration
                  - period_spacing
                  - capture_variable
                  - array_init
                  - explicit_self
                  - colon
                  - unused_import
                  - typesafe_array_init
                  - unused_declaration
                  - empty_count
                  - force_cast
                  - force_unwrapping
                  - line_length
                trailing_comma:
                  mandatory_comma: true
                opt_in_rules:
                  - non_overridable_class_declaration
                  - period_spacing
                  - array_init
                  - empty_count
                  - force_unwrapping
                analyzer_rules:
                  - capture_variable
                  - explicit_self
                  - unused_import
                  - typesafe_array_init
                  - unused_declaration

                """,
            rejected: true,
            expected: .exactly([
                "trailing_comma", "vertical_whitespace", "non_overridable_class_declaration",
                "period_spacing", "capture_variable", "array_init", "explicit_self", "colon",
                "unused_import", "typesafe_array_init", "unused_declaration", "empty_count",
                "force_cast", "force_unwrapping", "line_length",
            ]),
            included: ["Sources", "Tests"],
            excluded: [".build"],
            strict: true,
            settings: ["trailing_comma": "mandatory_comma: true"]
        ),
        Case(
            name: "Old Rule Browser output: opt-in rule only in opt_in_rules, disabled rule left in only_rules",
            yaml: """
                only_rules:
                  - force_cast
                  - todo
                  - trailing_comma
                opt_in_rules:
                  - empty_count
                disabled_rules:
                  - todo

                """,
            rejected: true,
            expected: .exactly(["force_cast", "trailing_comma", "empty_count"])
        ),
        Case(
            name: "only_rules beside analyzer_rules, no overlap: accepted, and SwiftLint runs both",
            yaml: """
                only_rules:
                  - force_cast
                  - empty_count
                analyzer_rules:
                  - unused_import

                """,
            rejected: false,
            expected: .exactly(["force_cast", "empty_count", "unused_import"])
        ),
        Case(
            name: "An empty only_rules is default mode, so opt_in_rules and disabled_rules are accepted",
            yaml: """
                included:
                  - Sources
                only_rules: []
                opt_in_rules:
                  - empty_count
                  - force_unwrapping
                disabled_rules:
                  - todo
                  - force_cast
                analyzer_rules:
                  - unused_import
                line_length:
                  warning: 150
                closure_body_length:
                  warning: 50

                """,
            rejected: false,
            expected: .defaultMode(
                enabled: ["empty_count", "force_unwrapping", "unused_import", "line_length", "trailing_comma"],
                disabled: ["todo", "force_cast", "explicit_self", "closure_body_length"]
            ),
            included: ["Sources"],
            settings: ["line_length": "warning: 150"]
        ),
        Case(
            name: "disabled_rules wins over opt_in_rules and analyzer_rules",
            yaml: """
                opt_in_rules:
                  - empty_count
                  - force_unwrapping
                analyzer_rules:
                  - unused_import
                  - explicit_self
                disabled_rules:
                  - empty_count
                  - unused_import

                """,
            rejected: false,
            expected: .defaultMode(
                enabled: ["force_unwrapping", "explicit_self", "force_cast"],
                disabled: ["empty_count", "unused_import"]
            )
        ),
        Case(
            name: "only_rules beside the deprecated enabled_rules alias is rejected",
            yaml: """
                only_rules:
                  - force_cast
                enabled_rules:
                  - empty_count

                """,
            rejected: true,
            expected: .exactly(["force_cast", "empty_count"])
        ),
        Case(
            name: "A single-string only_rules is a one-rule list",
            yaml: "only_rules: force_cast\n",
            rejected: false,
            expected: .exactly(["force_cast"])
        ),
        Case(
            name: "Single-string only_rules beside a single-string opt_in_rules is rejected",
            yaml: "only_rules: force_cast\nopt_in_rules: empty_count\n",
            rejected: true,
            expected: .exactly(["force_cast", "empty_count"])
        ),
        Case(
            name: "An analyzer rule under opt_in_rules beside only_rules folds into only_rules",
            yaml: """
                only_rules:
                  - force_cast
                opt_in_rules:
                  - unused_import

                """,
            rejected: true,
            expected: .exactly(["force_cast", "unused_import"])
        ),
        Case(
            name: "A disabled analyzer rule leaves analyzer_rules too",
            yaml: """
                only_rules:
                  - force_cast
                disabled_rules:
                  - unused_import
                analyzer_rules:
                  - unused_import
                  - explicit_self

                """,
            rejected: true,
            expected: .exactly(["force_cast", "explicit_self"])
        ),
        Case(
            name: "An only_rules whose entries are all commented out is null: default mode, accepted",
            yaml: """
                only_rules:
                  # - force_cast
                disabled_rules:
                  - todo

                """,
            rejected: false,
            expected: .defaultMode(enabled: ["force_cast", "line_length"], disabled: ["todo", "empty_count"])
        ),
        Case(
            name: "A null opt_in_rules beside only_rules is no conflict",
            yaml: """
                only_rules:
                  - force_cast
                opt_in_rules: ~
                disabled_rules:

                """,
            rejected: false,
            expected: .exactly(["force_cast"])
        ),
        Case(
            name: "Every only_rules entry disabled: the repair keeps only_rules rather than empty it",
            yaml: """
                only_rules:
                  - todo
                disabled_rules:
                  - todo

                """,
            rejected: true,
            expected: .exactly(["todo"])
        ),
    ] + aliasCases
}
