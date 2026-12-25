//
//  YAMLConfigurationEngine.YAMLConfig+LinkedSettings.swift
//  SwiftLintRuleStudio
//
//  A rule's settings where the file pulls in others with `parent_config` and `child_config`
//

/// The config a file pulls in that a rule's settings come from, by its path from the workspace, or its URL.
nonisolated public enum LinkedSettingsSource: Equatable, Sendable {
    /// Read before the file, which can have settings of its own instead.
    case parentConfig(String)
    /// Read after the file, so what that has for the rule doesn't count.
    case childConfig(String)

    public var name: String {
        switch self {
        case .parentConfig(let name), .childConfig(let name): name
        }
    }
}

/// SwiftLint takes all of a rule's settings from the last file that has any for it. One option in the file hides
/// every option a `parent_config` sets.
public extension YAMLConfigurationEngine.YAMLConfig {
    /// The settings SwiftLint takes for `ruleId`: the file's, or those of a config it pulls in. Nil if none has any the
    /// engine can read.
    func settingsInEffect(of ruleId: String) -> RuleConfiguration? {
        linkedSettings.settings(of: ruleId, around: self)?.0 ?? settings(of: ruleId)
    }

    /// The config the file pulls in that the settings in effect come from, or nil if they are the file's own.
    func linkedSource(ofSettingsOf ruleId: String) -> LinkedSettingsSource? {
        linkedSettings.settings(of: ruleId, around: self)?.1
    }

    /// The options in effect for `ruleId`, without those that are of another type than SwiftLint wants, such as
    /// `ignores_urls: 3`. For them, Rule Detail shows the default.
    func optionsInEffect(of ruleId: String) -> RuleParameterValues {
        let settings = settingsInEffect(of: ruleId)
        var options = RuleParameterValues(readFrom: settings)
        for name in Self.optionsOfAnotherType(in: settings, of: ruleId) { options.values[name] = nil }
        return options
    }

    internal static func optionsOfAnotherType(in settings: RuleConfiguration?, of ruleId: String) -> Set<String> {
        RuleOptionValues(settings?.parameters ?? [:], of: RuleSwitches.canonical(ruleId)).ofAnotherType
    }

    /// Changes the settings in effect for `ruleId` to `settings`, whose `parameters` are the options as
    /// ``RuleParameterValues`` has them. The file gets all of them that differ from their default in `parameters`,
    /// SwiftLint's list of the rule's options, also where a `parent_config` sets them. Without a change to them, all
    /// settings stay as they're written, with their comments, also a default that a change would leave out.
    ///
    /// Throws if a `child_config` has the rule's settings: SwiftLint reads it last.
    mutating func changeSettings(
        of ruleId: String,
        to settings: RuleConfiguration,
        parameters: [RuleParameter]?
    ) throws {
        let current = settingsInEffect(of: ruleId)
        let currentOptions = optionsInEffect(of: ruleId)
        let options = RuleParameterValues(values: Self.leavingOut(
            Self.optionsOfAnotherType(in: settings, of: ruleId),
            of: settings.parameters ?? [:],
            ifIn: current
        ))
        guard settings.severity != current?.severity
            || options.overrides(of: parameters) != currentOptions.overrides(of: parameters)
            || !options.hasSameAccessLevels(as: currentOptions, parameters: parameters) else { return }
        var changed = self
        let written = optionsToWrite(options, of: ruleId, severity: settings.severity, parameters: parameters)
        changed.replaceSettings(
            of: ruleId,
            with: RuleConfiguration(
                enabled: settings.enabled,
                severity: settings.severity,
                parameters: written.isEmpty ? nil : written
            )
        )
        if case let .childConfig(name) = changed.linkedSource(ofSettingsOf: ruleId) {
            throw YAMLConfigError.settingsDecidedByChildConfigs([name: [ruleId]])
        }
        self = changed
    }

    /// What a save writes for `options`: see ``RuleParameterValues/overrides(of:)``. With nothing to write, these are
    /// the defaults of the options a `parent_config` sets, so that the rule doesn't get those back. If it sets none
    /// that are in `parameters`, there is still nothing, and a save writes `{}`: see ``hidesParentSettings(of:)``.
    func optionsToWrite(
        _ options: RuleParameterValues,
        of ruleId: String,
        severity: Severity?,
        parameters: [RuleParameter]?
    ) -> [String: AnyCodable] {
        let overrides = options.overrides(of: parameters)
        guard overrides.isEmpty, severity == nil,
              let hidden = linkedSettings.settingsBeforeFile(of: ruleId) else { return overrides }
        return RuleParameterValues.defaults(of: parameters, setIn: hidden)
    }

    /// Whether the file's entry for `ruleId`, which sets nothing, keeps the rule from having what a `parent_config`
    /// sets.
    internal func hidesParentSettings(of ruleId: String) -> Bool {
        guard let hidden = linkedSettings.settingsBeforeFile(of: ruleId),
              hidden.severity != nil || hidden.parameters?.isEmpty == false else { return false }
        return LinkedSettings.countsWithoutSettings(ruleId, in: self)
    }

    /// Whether a copy of the file, with `ruleId` on, has an entry for it that sets nothing, so that SwiftLint gives
    /// the rule its defaults. It rejects `{severity: 3}` for most rules, and keeps what an earlier config sets.
    internal func setsNothing(for ruleId: String) -> Bool {
        if LinkedSettings.emptyRules(in: passthroughNodes).contains(RuleSwitches.canonical(ruleId)) { return true }
        guard let own = settings(of: ruleId), own.severity == nil, own.parameters?.isEmpty != false else {
            return false
        }
        return LinkedSettings.takes(own, for: ruleId, in: self) && hidesParentSettings(of: ruleId)
    }

    /// Throws if a config the file pulls in with `child_config` has the settings of one of `rules`, and gives it
    /// another severity.
    func checkLinkedSettings(allow severity: Severity, of rules: [Rule]) throws {
        var decided: [String: [String]] = [:]
        for rule in rules {
            if let child = child(keeping: rule.id, from: severity) {
                decided[child, default: []].append(rule.id)
            }
        }
        guard decided.isEmpty else { throw YAMLConfigError.settingsDecidedByChildConfigs(decided) }
    }

    /// Those of `rules` that a config the file pulls in with `child_config` keeps from having `severity`.
    func overruledByLinkedConfigs(_ rules: [Rule], severity: Severity) -> [Rule] {
        rules.filter { child(keeping: $0.id, from: severity) != nil }
    }

    /// The name of the `child_config` that has the rule's settings, and another severity.
    private func child(keeping ruleId: String, from severity: Severity) -> String? {
        guard let (settings, source) = linkedSettings.settings(of: ruleId, around: self),
              case let .childConfig(name) = source, settings.severity != severity else { return nil }
        return name
    }
}
