//
//  YAMLConfigurationEngine.YAMLConfig+RuleSettings.swift
//  SwiftLintRuleStudio
//

import Yams

/// A rule's own settings, wherever the file has them.
///
/// SwiftLint reads a rule's settings under its current name or a deprecated alias
/// (`variable_name` for `identifier_name`), as a mapping, or as a bare severity
/// (`force_cast: error`) or a list of levels (`line_length: [120, 200]`), which the engine
/// holds as passthrough nodes. Looking up `rules[ruleId]` alone misses the others, and
/// writing there puts a second block beside an alias's. SwiftLint rejects a file with both
/// ("Multiple configurations found") and lints with its defaults.
///
/// `custom_rules` is in the rule catalog too, but what the file has there is the user's own
/// rules, not settings. Nothing here reads, writes or removes a key like that.
public extension YAMLConfigurationEngine.YAMLConfig {

    /// The settings the file has for `ruleId`, or nil if it has none the engine can read.
    func settings(of ruleId: String) -> RuleConfiguration? {
        let name = settingsName(of: ruleId)
        return rules[name] ?? Self.shorthandSettings(in: passthroughNodes[name])
    }

    /// Gives `ruleId` these settings, under the name the file already has them under. A bare
    /// severity or a list of levels stays as it's written unless the settings differ from it.
    mutating func setSettings(_ settings: RuleConfiguration, of ruleId: String) {
        guard settings != self.settings(of: ruleId) else { return }
        replaceSettings(of: ruleId, with: settings)
    }

    /// The same, also when the file has what looks like these settings already. SwiftLint may reject that:
    /// `warning: "80"` for `warning: 80`, or `function_body_length: error` for a block with the severity.
    internal mutating func replaceSettings(of ruleId: String, with settings: RuleConfiguration) {
        guard !YAMLConfigurationEngine.reservedTopLevelKeys.contains(ruleId) else { return }
        let current = self.settings(of: ruleId)
        let name = settingsName(of: ruleId)
        var settings = settings
        let unread = Self.optionsOfAnotherType(in: settings, of: ruleId)
        if let options = settings.parameters, !unread.isEmpty {
            // SwiftLint would reject the change for one of these.
            let kept = Self.leavingOut(unread, of: options, ifIn: current)
            settings.parameters = kept.isEmpty ? nil : kept
        }
        if !RuleOptionValues.canHaveSeverity(RuleSwitches.canonical(ruleId)) { settings.severity = nil }
        rules[name] = settings
        // One that SwiftLint can't read would have it reject the change.
        if settings.severity == nil { writtenSeverities[name] = nil }
        writtenSwitches[name] = nil
        if settings.severity == nil, settings.parameters?.isEmpty != false,
           linkedSettings.settingsBeforeFile(of: ruleId) != nil {
            emptyBlockRules.insert(name)
        }
        if current != nil {
            // Without any settings the rule leaves the file, unless a `parent_config` has some, and a save would write
            // this one again.
            passthroughNodes[name] = nil
        }
    }

    /// `options` without those in `names` that are the same in `current`, what a file has.
    internal static func leavingOut(
        _ names: Set<String>,
        of options: [String: AnyCodable],
        ifIn current: RuleConfiguration?
    ) -> [String: AnyCodable] {
        options.filter { name, value in !names.contains(name) || value != current?.parameters?[name] }
    }

    /// Gives the rules that are on this severity, and returns the others, which stay as they are.
    /// SwiftLint warns on every run about settings for a rule that is off.
    ///
    /// The options a `parent_config` gives a rule go into the file with it. A rule whose settings a `child_config` has
    /// stays as it is, and isn't among those returned: see ``checkLinkedSettings(allow:of:)``. Nor is
    /// `required_enum_case`, which has a severity for each case and none of its own.
    mutating func setSeverity(_ severity: Severity, of rules: [Rule]) -> [Rule] {
        var skipped: [Rule] = []
        for rule in rules {
            guard RuleEnablementResolver.isRuleEnabled(rule, config: self) else {
                skipped.append(rule)
                continue
            }
            if case .childConfig = linkedSource(ofSettingsOf: rule.id) { continue }
            guard RuleOptionValues.canHaveSeverity(rule.id) else { continue }
            var settings = settingsInEffect(of: rule.id) ?? RuleConfiguration(enabled: true)
            guard settings.severity != severity else { continue }
            settings.severity = severity
            replaceSettings(of: rule.id, with: settings)
        }
        return skipped
    }

    /// Turns `ruleId` on: in the rule lists, through ``enableRule(_:kind:)``, and in its
    /// settings, which it keeps. One without any gets no entry where a config the file pulls in has some: an empty one
    /// would hide them.
    mutating func turnOnRule(_ ruleId: String, kind: RuleListKind) {
        let name = settingsName(of: ruleId)
        if rules[name] != nil {
            rules[name]?.enabled = true
            // SwiftLint would reject the settings for it.
            writtenSwitches[name] = nil
        } else if settings(of: ruleId) == nil, linkedSource(ofSettingsOf: ruleId) == nil {
            setSettings(RuleConfiguration(enabled: true), of: ruleId)
        }
        enableRule(ruleId, kind: kind)
    }

    /// Turns `ruleIds` off: in the rule lists, through ``disableRules(_:kind:)``, and by taking
    /// their settings out of the file, under every name it has them under. SwiftLint warns on
    /// every run about settings for a rule that is off.
    ///
    /// Throws as ``disableRules(_:kind:)`` does, having changed nothing.
    mutating func turnOffRules(_ ruleIds: [String], kind: (String) -> RuleListKind) throws {
        try disableRules(ruleIds, kind: kind)
        for ruleId in ruleIds {
            // An entry that is off is never written; see `collectTopLevelKeyValues(from:)`.
            rules[ruleId, default: RuleConfiguration(enabled: false)].enabled = false
            for name in configuredNames(of: ruleId) {
                rules[name]?.enabled = false
                passthroughNodes.removeValue(forKey: name)
            }
        }
    }

    /// The rules the file has settings for that the engine can read, by their current names.
    internal var rulesWithSettings: Set<String> {
        Set((Array(rules.keys) + shorthandRules.keys).map(SwiftLintDeprecations.currentName(of:)))
    }

    /// Rules set with a severity on its own (`force_cast: error`) or a list of levels, keyed as written.
    internal var shorthandRules: [String: RuleConfiguration] {
        Dictionary(uniqueKeysWithValues: unmodeledRuleKeys.compactMap { key in
            Self.shorthandSettings(in: passthroughNodes[key]).map { (key, $0) }
        })
    }

    /// The settings `node` gives a rule: a severity on its own, or a list of levels, the warning
    /// level first. Without a second number the rule has no error level. SwiftLint leaves out any
    /// after that, and takes no list with something other than whole numbers in it.
    private static func shorthandSettings(in node: Node?) -> RuleConfiguration? {
        if let severity = severity(in: node) {
            return RuleConfiguration(severity: severity)
        }
        guard let node, node.sequence != nil,
              let levels = try? YAMLConfigurationEngine.nodeToAny(node) as? [Int], !levels.isEmpty else { return nil }
        let parameters = zip(["warning", "error"], levels).map { ($0, AnyCodable($1)) }
        return RuleConfiguration(parameters: Dictionary(uniqueKeysWithValues: parameters))
    }

    /// Replaces the settings of every rule `other` configures with the ones it has, under the
    /// name this file already has them under. A bare severity, a list of levels and settings the
    /// engine can't read arrive as they're written. Settings SwiftLint can't read set nothing, so
    /// this file keeps its own.
    internal mutating func takeSettings(from other: Self) {
        let names = Array(other.rules.keys) + other.unmodeledRuleKeys
        let configured = Set(names.map(SwiftLintDeprecations.currentName(of:)))
        let invalidHere = rulesWithInvalidSettings
        for ruleId in configured.subtracting(other.rulesWithInvalidSettings) {
            // Settings SwiftLint rejects can look the same: `warning: "80"`, or a `severity: 3` beside them.
            if let settings = other.settings(of: ruleId), settings == self.settings(of: ruleId),
               !invalidHere.contains(ruleId) { continue }
            let name = settingsName(of: ruleId)
            let otherName = other.settingsName(of: ruleId)
            rules[name] = other.rules[otherName]
            writtenSeverities[name] = other.writtenSeverities[otherName]
            writtenSwitches[name] = other.writtenSwitches[otherName]
            passthroughNodes[name] = other.rules[otherName] == nil ? other.passthroughNodes[otherName] : nil
        }
    }

    /// See ``emptyBlockRules``.
    static func emptyBlockRuleKeys(in dict: [String: Any]) -> Set<String> {
        Set(dict.filter { key, value in
            !YAMLConfigurationEngine.reservedTopLevelKeys.contains(key)
                && (value as? [String: Any])?.keys.allSatisfy { $0 == "enabled" } == true
        }.keys)
    }

    /// See the property of this name.
    internal static func writtenSeverities(in dict: [String: Any]) -> [String: AnyCodable] {
        dict.filter { !YAMLConfigurationEngine.reservedTopLevelKeys.contains($0.key) }.compactMapValues { value in
            guard let block = value as? [String: Any], let written = block["severity"],
                  written as? String != YAMLConfigurationEngine.parseSeverity(from: block)?.rawValue
                      || !(written is String) else { return nil }
            return AnyCodable(written)
        }
    }

    /// See the property of this name.
    internal static func writtenSwitches(in dict: [String: Any]) -> [String: AnyCodable] {
        dict.filter { RuleOptionValues.rulesReadingEveryKey.contains($0.key) }.compactMapValues { value in
            (value as? [String: Any])?["enabled"].map { AnyCodable($0) }
        }
    }

    /// How a save writes the severity in the block of `name`, a rule as the file has it, if that isn't as `rules` has
    /// it. What the file has stays until the rule gets another severity.
    internal func writtenSeverity(of name: String) -> AnyCodable? {
        writtenSeverities[name].flatMap { written in
            YAMLConfigurationEngine.parseSeverity(from: ["severity": written.value]) == rules[name]?.severity
                ? written : nil
        }
    }

    /// The rules whose settings are a block with a `severity` that isn't one.
    internal var unreadSeverityRules: Set<String> {
        Set(writtenSeverities.keys.filter { rules[$0]?.severity == nil && writtenSeverity(of: $0) != nil })
    }

    /// Rules whose settings SwiftLint can't read, by their current names: nothing at all, a bare
    /// `true` or `false`, or what it rejects for the rule, such as `force_cast: 130`. It calls the
    /// line invalid and runs the rule with its defaults, so `force_cast: false` doesn't turn a rule
    /// off. Beside `disabled_rules`, which does, such a line only repeats what the list says.
    internal var rulesWithInvalidSettings: Set<String> {
        let disabled = Set((disabledRules ?? []).map(SwiftLintDeprecations.currentName(of:)))
        let invalid = rules.filter { ruleId, settings in
            settings.enabled
                ? settings.severity == nil && settings.parameters?.isEmpty != false
                    || !LinkedSettings.takes(settings, for: ruleId, in: self)
                : !disabled.contains(SwiftLintDeprecations.currentName(of: ruleId))
        }
        let setToNothing = LinkedSettings.emptyRules(in: passthroughNodes)
        let unmodeled = unmodeledRuleKeys.filter { ruleId in
            if passthroughNodes[ruleId]?.null != nil { return true }
            // Quoted, they set nothing either.
            switch passthroughNodes[ruleId]?.string {
            case "true": return true
            case "false": return !disabled.contains(SwiftLintDeprecations.currentName(of: ruleId))
            default: break
            }
            if let settings = Self.shorthandSettings(in: passthroughNodes[ruleId]) {
                return !LinkedSettings.takes(settings, for: ruleId, in: self)
            }
            return LinkedSettings.isListed(ruleId) && !setToNothing.contains(RuleSwitches.canonical(ruleId))
        }
        return Set((Array(invalid.keys) + unmodeled).map(SwiftLintDeprecations.currentName(of:)))
    }

    /// The name to read and write `ruleId`'s settings under: the one the file has, or else
    /// `ruleId`. A file with several is rejected already, and the current name goes first.
    private func settingsName(of ruleId: String) -> String {
        configuredNames(of: ruleId).first ?? ruleId
    }

    /// The names the file has settings for `ruleId` under, its current name first.
    private func configuredNames(of ruleId: String) -> [String] {
        let currentName = SwiftLintDeprecations.currentName(of: ruleId)
        let aliases = SwiftLintDeprecations.ruleAliases.filter { $0.value == currentName }.keys.sorted()
        return ([currentName] + aliases).filter { name in
            !YAMLConfigurationEngine.reservedTopLevelKeys.contains(name)
                && (rules[name] != nil || passthroughNodes[name] != nil)
        }
    }
}
