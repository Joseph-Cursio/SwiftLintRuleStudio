import Foundation
import SwiftLintCLISeam
import Yams

extension YAMLConfigurationEngine {

    /// Parse `.swiftlint.yml` text into a ``YAMLConfig``.
    ///
    /// The inverse half of ``serialize(_:)``, and the whole of what ``load()``
    /// does once the file has been read. Pure: it reads no engine state and
    /// mutates none, so `parse(serialize(config))` can be exercised without
    /// touching the filesystem.
    ///
    /// Everything the config carries is derived here — the modeled fields from
    /// the YAML tree, and `comments` / `keyOrder` from the raw text, which the
    /// tree has already discarded.
    ///
    /// - Parameter yaml: The contents of a `.swiftlint.yml`.
    /// - Returns: The parsed configuration.
    ///   Text with nothing in it — no more than comments, or a `---` with
    ///   nothing after it — is an empty one, as SwiftLint reads it.
    /// - Throws: ``YAMLConfigError/parseError(_:)`` if the text is not YAML,
    ///   holds something other than a mapping, has a list or a mapping for a key, or
    ///   nests them deeper than ``ConfigurationYAML`` reads.
    public static func parse(_ yaml: String) throws -> YAMLConfig {
        try parse(yaml, passingThrough: capitalizedSwitchKeys)
    }

    /// The same, but the top-level keys `untouched` finds aren't read: they are written back as they are,
    /// but for a `rules` block, which is left out.
    static func parse(_ yaml: String, passingThrough untouched: (Node) throws -> Set<String>) throws -> YAMLConfig {
        do {
            guard let node = try ConfigurationYAML.compose(yaml), node.null == nil else {
                return YAMLConfig()
            }

            let untouchedKeys = try untouched(node)
            let dict = try nodeToDictionary(node).filter { !untouchedKeys.contains($0.key) }
            let parsed = try parseDictionaryToConfig(dict)

            var config = YAMLConfig()
            config.rules = parsed.rules
            config.included = parsed.included
            config.excluded = parsed.excluded
            config.reporter = parsed.reporter
            config.disabledRules = parsed.disabledRules
            config.optInRules = parsed.optInRules
            config.analyzerRules = parsed.analyzerRules
            config.onlyRules = parsed.onlyRules

            // Preserve any top-level keys the modeled path won't re-emit
            // (custom_rules, scalar rule shorthands like `line_length: 120`, …).
            // `enabled_rules` is modeled only when it is the list SwiftLint reads; beside
            // `opt_in_rules` SwiftLint ignores it, so it rides through untouched.
            let readsEnabledRules = dict["opt_in_rules"] == nil && config.optInRules != nil
            config.unreadNodes = Self.unreadNodes(from: node, parsed: parsed)
            let modeledKeys = Self.modeledReservedKeys
                .union(config.rules.keys)
                .union(readsEnabledRules ? ["enabled_rules"] : [])
                .union(config.unreadNodes.keys)
            config.passthroughNodes = Self.passthroughNodes(from: node, modeledKeys: modeledKeys)
            config.scalarShorthandRules = Self.scalarShorthandRuleKeys(in: dict)
            config.emptyBlockRules = YAMLConfig.emptyBlockRuleKeys(in: dict)
            config.writtenSeverities = YAMLConfig.writtenSeverities(in: dict)
            config.writtenSwitches = YAMLConfig.writtenSwitches(in: dict)
            config.singleStringLists = Self.listKeys.filter { dict[$0] is String }
            config.writtenSets = dict.compactMapValues { $0 as? YAMLTaggedValue }
                .filter { Self.listKeys.contains($0.key) }

            // Layout, recovered from the raw text rather than the tree.
            config.comments = Self.comments(in: yaml, holding: node)
            config.keyOrder = Self.keyOrder(in: yaml)
            if readsEnabledRules {
                // `opt_in_rules` takes the place of the `enabled_rules` it was read from.
                config.keyOrder = config.keyOrder.map { $0 == "enabled_rules" ? "opt_in_rules" : $0 }
                config.comments["opt_in_rules"] = config.comments.removeValue(forKey: "enabled_rules")
                if dict["enabled_rules"] is String { config.singleStringLists.insert("opt_in_rules") }
                config.writtenSets["opt_in_rules"] = dict["enabled_rules"] as? YAMLTaggedValue
            }

            return config
        } catch {
            throw YAMLConfigError.parseError(error.localizedDescription)
        }
    }

    /// Convert a YAML node into a Swift dictionary
    public static func nodeToDictionary(_ node: Node) throws -> [String: Any] {
        guard case .mapping(let mapping) = node else {
            throw YAMLConfigError.parseError("Expected mapping node")
        }

        var dict: [String: Any] = [:]
        for (keyNode, valueNode) in mapping {
            guard let key = keyNode.string else {
                continue
            }
            dict[key] = try nodeToAny(valueNode)
        }
        return dict
    }

    /// The value of `node`, typed as SwiftLint types it.
    static func nodeToAny(_ node: Node) throws -> Any {
        switch node {
        case .scalar(let scalar):
            return parseScalarValue(scalar)

        case .mapping:
            let contents = try nodeToDictionary(node)
            return try YAMLTaggedValue(node, contents: contents) ?? contents

        case .sequence(let sequence):
            let contents = try sequence.map(nodeToAny)
            return try YAMLTaggedValue(node, contents: contents) ?? contents

        case .alias:
            return try nodeToDictionary(node)
        }
    }

    /// A scalar's value, typed as SwiftLint types it: text, a `Bool`, an `Int`, a `Double`, a
    /// ``YAMLNullOrDate``, or a ``YAMLTaggedValue`` for a `!!binary`.
    ///
    /// Yams tells the type: an explicit tag decides (`!!str 5` is text, and so is anything with a tag
    /// of its own, like `!hint 5`), quotes make text, and what else a plain scalar is depends on how
    /// it reads. What SwiftLint can't make a value of is text too: `yes` is a switch to YAML, but
    /// only `true` and `false`, in any case, are to SwiftLint. The type has to survive a save as
    /// well: a number written back in quotes SwiftLint rejects as invalid configuration.
    static func parseScalarValue(_ scalar: Node.Scalar) -> Any {
        let value = scalar.string
        switch Resolver.default.resolveTag(of: .scalar(scalar)) {
        case .bool:
            return ["true": true, "false": false][value.lowercased()] ?? value

        case .int:
            return Int(value) ?? value

        case .float:
            return Double(value) ?? value

        case .null:
            return NSNull.construct(from: scalar) == nil ? value : YAMLNullOrDate.null

        case .timestamp:
            return Date.construct(from: scalar) == nil ? value : YAMLNullOrDate.date(value)

        case .binary:
            return YAMLTaggedValue(binary: scalar) ?? value

        default:
            return value
        }
    }

    /// Parse a dictionary into a SwiftLintConfiguration struct
    public static func parseDictionaryToConfig(_ dict: [String: Any]) throws -> SwiftLintConfiguration {
        var config = SwiftLintConfiguration()
        parseReservedFields(from: dict, into: &config)
        parseLegacyRulesBlock(from: dict, into: &config)
        parseTopLevelRuleConfigurations(from: dict, into: &config)
        return config
    }

    private static func parseReservedFields(from dict: [String: Any], into config: inout SwiftLintConfiguration) {
        config.included = stringList(dict["included"])
        config.excluded = stringList(dict["excluded"])
        config.reporter = dict["reporter"] as? String
        config.disabledRules = stringList(dict["disabled_rules"])
        // SwiftLint reads the deprecated `enabled_rules` when `opt_in_rules` is absent
        // (`dict[optInRules] ?? dict[enabledRules]`). Modeling it as `opt_in_rules` means a
        // save writes it back under the current name — left unmodeled, the first opt-in rule
        // the app wrote would add an `opt_in_rules` that silently shadowed it, and its
        // conflict with `only_rules` would go unseen.
        config.optInRules = dict["opt_in_rules"] != nil
            ? stringList(dict["opt_in_rules"])
            : stringList(dict["enabled_rules"])
        config.analyzerRules = stringList(dict["analyzer_rules"])
        config.onlyRules = stringList(dict["only_rules"])
    }

    /// A list of rules or paths as SwiftLint reads it: a sequence, a `!!set`, or a single string as a
    /// one-entry list.
    ///
    /// Reading only sequences turned `only_rules: force_cast` into no list, and the key is
    /// modeled, so it wasn't passed through either: the next save dropped it and the file
    /// went from one rule to every default rule. `excluded: Pods` went the same way, and the
    /// next lint took in everything under Pods.
    ///
    /// SwiftLint reads no list in a key with no value (every entry commented out, or `~`), nor in
    /// one with anything but text in it: a number, `true`, a date or an empty item.
    private static func stringList(_ value: Any?) -> [String]? {
        (value as? [String]) ?? (value as? String).map { [$0] } ?? (value as? YAMLTaggedValue)?.setEntries
    }

    /// The nodes of the lists, and the reporter, that the file has a value for but `parsed` has
    /// none of. See ``YAMLConfig/unreadNodes``.
    private static func unreadNodes(from node: Node, parsed: SwiftLintConfiguration) -> [String: Node] {
        let nodes = passthroughNodes(from: node, modeledKeys: [])
        var isRead = [
            "included": parsed.included != nil,
            "excluded": parsed.excluded != nil,
            "reporter": parsed.reporter != nil,
            "disabled_rules": parsed.disabledRules != nil,
            "opt_in_rules": parsed.optInRules != nil,
            "analyzer_rules": parsed.analyzerRules != nil,
            "only_rules": parsed.onlyRules != nil,
        ]
        if nodes["opt_in_rules"] == nil {
            isRead["enabled_rules"] = parsed.optInRules != nil
        }
        return nodes.filter { isRead[$0.key] == false }
    }

    // Tolerant read of the legacy `rules:` block (older versions of this app
    // emitted it; SwiftLint rejects it). Parsing it here lets those files
    // round-trip into the correct top-level layout on next save, and any
    // `enabled: false` entries get migrated into `disabled_rules`.
    private static func parseLegacyRulesBlock(from dict: [String: Any], into config: inout SwiftLintConfiguration) {
        guard let rulesDict = dict["rules"] as? [String: Any] else { return }
        config.rules = parseRulesConfig(from: rulesDict)
        var migrated = config.disabledRules ?? []
        for (ruleId, ruleConfig) in config.rules where !ruleConfig.enabled {
            if !migrated.contains(ruleId) {
                migrated.append(ruleId)
            }
        }
        if !migrated.isEmpty {
            config.disabledRules = migrated
        }
    }

    // Any top-level key not in the reserved set is treated as a per-rule
    // configuration — that matches SwiftLint's actual schema.
    private static func parseTopLevelRuleConfigurations(
        from dict: [String: Any],
        into config: inout SwiftLintConfiguration
    ) {
        // A quoted `"true"` or `'false'` is a text to SwiftLint, so it rides through as any other text does.
        for (key, value) in dict where !Self.reservedTopLevelKeys.contains(key) && !(value is String) {
            if let ruleConfig = parseRuleConfiguration(from: value) {
                config.rules[key] = ruleConfig
            }
        }
    }

    /// Top-level YAML keys SwiftLint recognizes as configuration rather than
    /// rule identifiers. Anything not in this set is read as a rule config.
    static let reservedTopLevelKeys: Set<String> = [
        "rules", // legacy app-emitted block, handled separately above
        "included",
        "excluded",
        "reporter",
        "disabled_rules",
        "opt_in_rules",
        "enabled_rules", // deprecated alias of opt_in_rules, read into it
        "analyzer_rules",
        "only_rules",
        "whitelist_rules",
        "warning_threshold",
        "strict",
        "lenient",
        "cache_path",
        "swiftlint_version",
        "parent_config",
        "child_config",
        "remote_timeout",
        "remote_timeout_if_cached",
        "allow_zero_lintable_files",
        "treat_deprecated_as_warning",
        "force_exclude",
        "use_alternative_excluding",
        "use_nested_configs",
        "baseline",
        "write_baseline",
        "check_for_updates",
        "indentation",
        "custom_rules",
    ]

    // This set and `defaultTopLevelKeyOrder` (Serialization) overlap heavily but legitimately
    // diverge — they are related lists, not one list maintained twice — so SwiftProjectLint's
    // cross-file Parallel List Drift rule reports a false positive. `rules` belongs here (it is
    // parsed and migrated) but is intentionally never emitted, so it is absent from the emission
    // order; the passthrough keys (strict/lenient/warning_threshold) are the mirror case.
    // `enabled_rules` is absent too: `parse` models it only when it is the list SwiftLint
    // reads (no `opt_in_rules`), and then writes it back as `opt_in_rules`.
    // swiftprojectlint:disable:next parallel-list-drift
    /// Reserved top-level keys the engine actively models (parses *and* emits).
    static let modeledReservedKeys: Set<String> = [
        "rules", "included", "excluded", "reporter",
        "disabled_rules", "opt_in_rules", "analyzer_rules", "only_rules",
    ]

    /// The keys the engine models as a list of strings.
    private static let listKeys: Set<String> = [
        "included", "excluded", "disabled_rules", "opt_in_rules", "analyzer_rules", "only_rules",
    ]

    /// Captures the parsed YAML nodes for top-level keys the engine does not
    /// itself emit, so they survive a round-trip unchanged. This covers reserved
    /// keys we don't model (`custom_rules`, `warning_threshold`, …) *and* rule
    /// configs the engine can't parse into its model (e.g. the scalar shorthand
    /// `line_length: 120`, which isn't a bool or a mapping). `modeledKeys` is the
    /// set the modeled path will emit — every other top-level key passes through.
    static func passthroughNodes(from node: Node, modeledKeys: Set<String>) -> [String: Node] {
        guard case .mapping(let mapping) = node else { return [:] }
        var result: [String: Node] = [:]
        for (keyNode, valueNode) in mapping {
            guard let key = keyNode.string, !modeledKeys.contains(key) else { continue }
            result[key] = valueNode
        }
        return result
    }

    private static func parseRulesConfig(from rulesDict: [String: Any]) -> [String: RuleConfiguration] {
        var rules: [String: RuleConfiguration] = [:]
        for (ruleId, ruleValue) in rulesDict {
            if let ruleConfig = parseRuleConfiguration(from: ruleValue) {
                rules[ruleId] = ruleConfig
            }
        }
        return rules
    }

    private static func parseRuleConfiguration(from ruleValue: Any) -> RuleConfiguration? {
        if let switchOnly = switchConfiguration(from: ruleValue) {
            return switchOnly
        }
        // Scalar shorthand: `line_length: 120` is sugar for `{warning: 120}`.
        if let intValue = ruleValue as? Int {
            return RuleConfiguration(enabled: true, parameters: ["warning": AnyCodable(intValue)])
        }
        guard let ruleDict = ruleValue as? [String: Any] else {
            return nil
        }
        return parseComplexRuleConfiguration(from: ruleDict)
    }

    /// Non-reserved top-level rule keys whose value is a bare integer scalar —
    /// the `line_length: 120` shorthand — so serialization can re-emit them in
    /// that exact form instead of expanding to a mapping.
    static func scalarShorthandRuleKeys(in dict: [String: Any]) -> Set<String> {
        Set(dict.filter { key, value in !reservedTopLevelKeys.contains(key) && value is Int }.keys)
    }

    /// The configuration for a rule written as a bare boolean (`rule: true`, or in the legacy `rules:` block
    /// the string `"false"`), or nil when the value isn't one.
    private static func switchConfiguration(from ruleValue: Any) -> RuleConfiguration? {
        if let boolRuleValue = ruleValue as? Bool {
            return RuleConfiguration(enabled: boolRuleValue)
        }
        if let str = ruleValue as? String, str == "true" || str == "false" {
            return RuleConfiguration(enabled: str == "true")
        }
        return nil
    }

    private static func parseComplexRuleConfiguration(from ruleDict: [String: Any]) -> RuleConfiguration {
        let severity = parseSeverity(from: ruleDict)
        let enabled = parseEnabledValue(from: ruleDict)
        let parameters = parseRuleParameters(from: ruleDict)
        return RuleConfiguration(
            enabled: enabled,
            severity: severity,
            parameters: parameters
        )
    }

    static func parseSeverity(from ruleDict: [String: Any]) -> Severity? {
        guard let severityStr = ruleDict["severity"] as? String else {
            return nil
        }
        return Severity(rawValue: severityStr.lowercased())
    }

    static func parseEnabledValue(from ruleDict: [String: Any]) -> Bool {
        if let enabledValue = ruleDict["enabled"] as? Bool {
            return enabledValue
        }
        if let enabledStr = ruleDict["enabled"] as? String {
            return enabledStr.lowercased() == "true"
        }
        return true
    }

    private static func parseRuleParameters(from ruleDict: [String: Any]) -> [String: AnyCodable]? {
        var params: [String: AnyCodable] = [:]
        for (paramKey, paramValue) in ruleDict {
            if paramKey != "severity", paramKey != "enabled" {
                params[paramKey] = AnyCodable(paramValue)
            }
        }
        return params.isEmpty ? nil : params
    }
}
