//
//  RulePathPatterns.swift
//  SwiftLintRuleStudio
//
//  The regexes in a rule's settings that SwiftLint matches against a file's whole path.
//

import Foundation
import Yams

/// The regexes of one rule for the paths of the files it is for, or isn't, as one config has them.
nonisolated struct RulePathPatterns: Sendable {
    let ruleId: String
    /// The rule, and the key or keys the regexes are under, for a message.
    let name: String
    /// The folder the config is for, with its real path in the mirror; nil for the whole workspace.
    var folder: String?
    var included: [String] = []
    var excluded: [String] = []

    var isEmpty: Bool { included.isEmpty && excluded.isEmpty }

    /// Tells whether the rule is for the file at a path, as SwiftLint does.
    func makeMatcher() -> (String) -> Bool {
        let options: NSRegularExpression.Options = [.anchorsMatchLines, .dotMatchesLineSeparators]
        func regexes(_ patterns: [String]) -> [NSRegularExpression] {
            patterns.compactMap { try? NSRegularExpression(pattern: Self.withoutLeadingWildcard($0), options: options) }
        }
        let (including, excluding) = (regexes(included), regexes(excluded))
        return { path in
            func matches(_ regex: NSRegularExpression) -> Bool {
                regex.firstMatch(in: path, range: NSRange(path.startIndex..., in: path)) != nil
            }
            return (including.isEmpty || including.contains(where: matches)) && !excluding.contains(where: matches)
        }
    }

    /// `pattern` without a `.*` at its start, which changes nothing about whether it matches somewhere in a path, but
    /// takes long to try from each place in one.
    static func withoutLeadingWildcard(_ pattern: String) -> String {
        guard pattern.hasPrefix(".*") else { return pattern }
        let rest = pattern.dropFirst(2)
        return rest.first.map("+?{*".contains) == true ? pattern : String(rest)
    }
}

extension SimulationWorkspace {
    /// The path regexes in effect when `ruleId` is measured, in a workspace at `workspacePath`: the same ones in the
    /// same order for any such path. A nested config's are among them with those they may stand in for.
    func pathPatterns(
        of ruleId: String,
        parameterOverrides: [String: AnyCodable]?,
        workspacePath: String
    ) -> [RulePathPatterns] {
        let measuresOthers = ruleId == Self.disableCommandsRuleId
        var patterns: [RulePathPatterns] = []
        if measuresOthers || ruleId == RuleLists.customRulesId || customRuleIds.contains(ruleId) {
            let names = customRuleIds.contains(ruleId) ? [ruleId] : customRuleIds.sorted().filter { !isOff($0) }
            patterns += names.flatMap { name in
                inEffect { entry in
                    entry.original.usableCustomRuleIds.contains(name)
                        ? entry.original.customRuleSettings.last { $0.name == name } : nil
                }
                    .map { entry, rule in
                        let (included, excluded) = rule.settings.pathPatterns(workspacePath: workspacePath)
                        return RulePathPatterns(
                            ruleId: name,
                            name: "`included` or `excluded` of the custom rule \(name)",
                            folder: folder(of: entry),
                            included: included,
                            excluded: excluded
                        )
                    }
            }
        }
        // The only one of SwiftLint's own rules with such a setting.
        let fileName = "file_name"
        if ruleId == fileName || (measuresOthers && configs.contains { Self.turnsOn(fileName, $0) }) {
            patterns += inEffect { entry -> [String: AnyCodable]? in
                // The options to simulate stand in for the root config's own.
                let isRoot = entry.relativePath == ConfigTreeDiscovery.configFileName
                if ruleId == fileName, isRoot, let parameterOverrides { return parameterOverrides }
                // Turning on another rule leaves an entry with `enabled: false` out of the copy.
                guard ruleId == fileName || entry.original.rules[fileName]?.enabled != false else { return nil }
                guard !entry.original.setsNothing(for: fileName) else { return [:] }
                // SwiftLint goes by the config before one whose settings it rejects.
                guard !entry.original.rulesWithInvalidSettings.contains(fileName) else { return nil }
                return entry.original.rules[fileName].flatMap { rule in
                    rule.parameters ?? (rule.severity == nil ? nil : [:])
                }
            }.map { entry, parameters in
                let value = parameters["excluded_paths"]?.value
                let texts = (value as? String).map { [$0] } ?? (value as? [Any])?.compactMap { $0 as? String } ?? []
                return RulePathPatterns(
                    ruleId: fileName,
                    name: "`excluded_paths` of file_name",
                    folder: folder(of: entry),
                    excluded: texts.map { ConfigPathVariables.fillEvery($0, workspacePath: workspacePath) }
                )
            }
        }
        return patterns
    }

    /// Reports the commands that turn off a rule that found nothing, so its count depends on the other rules.
    static let disableCommandsRuleId = "superfluous_disable_command"

    /// The settings in effect of those `settings` finds in each config: the last of the root configuration, as one
    /// there replaces those before it, and each nested config's.
    private func inEffect<Settings>(_ settings: (ConfigEntry) -> Settings?) -> [(entry: ConfigEntry, Settings)] {
        let chain = rootConfiguration
        let strays = configs.filter { entry in
            entry.unusable == nil && !chain.contains { $0.relativePath == entry.relativePath }
        }
        let first = chain.compactMap { entry in settings(entry).map { (entry, $0) } }.first
        return [first].compactMap(\.self) + strays.compactMap { entry in settings(entry).map { (entry, $0) } }
    }

    /// The root config and those it pulls in, from the last child to the furthest parent.
    private var rootConfiguration: [ConfigEntry] {
        guard let root = configs.first(where: { $0.relativePath == ConfigTreeDiscovery.configFileName }) else {
            return []
        }
        func linked(by key: String) -> [ConfigEntry] {
            var line: [ConfigEntry] = []
            var last = root
            while let reference = last.original.passthroughNodes[key]?.string {
                let path = MirrorPaths.standardized(
                    ["/"] + place(of: last).dropLast() + reference.split(separator: "/").map(String.init)
                )
                guard line.count < configs.count,
                      let next = configs.first(where: { ["/"] + place(of: $0) == path && $0.isPulledIn }) else { break }
                line.append(next)
                last = next
            }
            return line
        }
        return linked(by: "child_config").reversed() + [root] + linked(by: "parent_config")
    }

    /// The path of `entry` in the folder that moves.
    private func place(of entry: ConfigEntry) -> [String] {
        let url = root.appendingPathComponent(entry.relativePath).standardizedFileURL
        return Array(url.pathComponents.dropFirst())
    }

    /// The real path of the folder a nested config is for; nil for one of the root configuration.
    private func folder(of entry: ConfigEntry) -> String? {
        guard !entry.isRootConfiguration else { return nil }
        let folder = root.appendingPathComponent(entry.relativePath).deletingLastPathComponent()
        return MirrorPaths.unprivate(StoredSpelling.realPath(of: folder) ?? folder.standardizedFileURL.path)
    }

    /// Whether the configs keep the custom rule `name` from running anywhere, as far as they surely do.
    private func isOff(_ name: String) -> Bool {
        let mayStart = configs.contains { entry in
            Self.turnsOn(name, entry) || (!entry.isRootConfiguration && Self.turnsOn(RuleLists.customRulesId, entry))
        }
        guard !mayStart else { return false }
        let restricted = configs.filter { $0.original.onlyRules?.isEmpty == false }
        guard restricted.isEmpty else {
            // With some custom rules by name, `only_rules` leaves out the others. With `custom_rules`, which the audit
            // adds to one that has none, all of them run, also those another config disables.
            return restricted.contains(where: \.isRootConfiguration) && restricted.allSatisfy { entry in
                let names = Set(entry.original.onlyRules ?? [])
                return !names.contains(RuleLists.customRulesId) && !names.isDisjoint(with: customRuleIds)
            }
        }
        return configs.contains { $0.isRootConfiguration && ($0.original.disabledRules ?? []).contains(name) }
    }

    private static func turnsOn(_ name: String, _ entry: ConfigEntry) -> Bool {
        ((entry.original.optInRules ?? []) + (entry.original.onlyRules ?? [])).contains { [name, "all"].contains($0) }
    }
}
