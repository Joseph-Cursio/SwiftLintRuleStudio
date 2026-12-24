//
//  RuleOptionValues.swift
//  SwiftLintRuleStudio
//
//  Whether SwiftLint takes what a configuration has for a rule's options
//

import Foundation

/// The options in a rule's block, and whether SwiftLint takes them. The rule's severity isn't among them.
struct RuleOptionValues {
    /// The rules that take no key they don't know in their block, or none that isn't text. For all others SwiftLint
    /// ignores an `enabled`.
    static let rulesReadingEveryKey: Set<String> = ["deployment_target", "file_header", "required_enum_case"]

    private static let platforms = ["iOS", "macOS", "tvOS", "watchOS"]

    /// The rule, by its current name.
    let ruleId: String
    let values: [String: Any]

    init(_ values: [String: AnyCodable], of ruleId: String) {
        self.ruleId = ruleId
        // What a merge key (`<<: *base`) brings in isn't read here.
        self.values = values.filter { $0.key != "<<" }.mapValues(\.value)
    }

    /// Whether the block of `ruleId`, a current name, can have a `severity`.
    static func canHaveSeverity(_ ruleId: String) -> Bool { ruleId != "required_enum_case" }

    /// The names of those that are of another type than the option is.
    var ofAnotherType: Set<String> {
        Set(values.filter { option, value in
            switch ruleId {
            case "deployment_target": !Self.isDeploymentTarget(option: option, value: value)
            case "file_header": !(value is String)
            default: RuleOptionForm.of(option, in: ruleId)?.isOfAnotherType(value) == true
            }
        }.keys)
    }

    var areTaken: Bool {
        switch ruleId {
        case "deployment_target": values.allSatisfy(Self.isDeploymentTarget)
        case "file_header": isFileHeader
        case "identifier_name", "type_name": isNameTaken && hasTakenForms
        case "missing_docs": hasAccessLevels
        case "multiline_call_arguments": hasTakenForms && hasTakenLineLimit
        case "required_enum_case": values.values.allSatisfy { $0 is [String: String] }
        default: hasTakenForms
        }
    }

    private var hasTakenForms: Bool {
        values.allSatisfy { option, value in RuleOptionForm.of(option, in: ruleId)?.takes(value) ?? true }
    }

    /// SwiftLint reads these in this order, and no further once one has nothing it can read.
    private var isNameTaken: Bool {
        for option in ["min_length", "max_length", "unallowed_symbols_severity"] {
            guard let value = values[option] else { continue }
            let isLength = option != "unallowed_symbols_severity"
            switch isLength ? RuleOptionForm.levels(in: value) : RuleOptionForm.severity(in: value) {
            case .valid: continue
            case .nothing: return true
            case .invalid: return false
            }
        }
        return values["validates_start_with_lowercase"].map(RuleOptionForm.isSeverityOrOff) ?? true
    }

    /// Each access level can be there once, under `warning` or `error`. A value that is neither a text nor a list of
    /// texts is ignored, as is one of the wrong type for any other option.
    private var hasAccessLevels: Bool {
        let levels = [RuleParameterValues.warningLevel, RuleParameterValues.errorLevel].flatMap { severity in
            values[severity] as? [String] ?? (values[severity] as? String).map { [$0] } ?? []
        }
        return RuleOptionForm.accessLevels.isSuperset(of: levels) && Set(levels).count == levels.count
    }

    private var hasTakenLineLimit: Bool {
        guard let limit = values["max_number_of_single_line_parameters"] as? Int else { return true }
        return limit == 1 || limit > 1 && values["allows_single_line"] as? Bool != false
    }

    /// Every value has to be text. A `required_string` or `forbidden_string` keeps the pattern from being read.
    private var isFileHeader: Bool {
        guard let texts = values as? [String: String] else { return false }
        return ["required", "forbidden"].allSatisfy { kind in
            let string = texts["\(kind)_string"]
            guard let text = string ?? texts["\(kind)_pattern"],
                  !text.contains("SWIFTLINT_CURRENT_FILENAME") else { return true }
            return string == nil
                ? RuleOptionForm.isPattern(text)
                : RuleOptionForm.isPattern(text, options: .ignoreMetacharacters)
        }
    }

    /// Whether `option` is a platform, and `value` a version of one to three numbers. SwiftLint ignores any after.
    private static func isDeploymentTarget(option: String, value: Any) -> Bool {
        let isPlatform = platforms.contains { platform in
            option == "\(platform)_deployment_target" || option == "\(platform)ApplicationExtension_deployment_target"
        }
        let parts = String(describing: value).components(separatedBy: ".")
        return isPlatform && parts.prefix(3).allSatisfy { Int($0) != nil }
    }
}
