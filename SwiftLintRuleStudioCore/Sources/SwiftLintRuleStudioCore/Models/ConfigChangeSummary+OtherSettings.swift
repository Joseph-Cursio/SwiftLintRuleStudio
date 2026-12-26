//
//  ConfigChangeSummary+OtherSettings.swift
//  SwiftLintRuleStudio
//
//  What changes besides rules and paths
//

import Yams

extension ConfigChangeSummary {
    /// Lines about the reporter and the settings the app doesn't model. `switched` are the rules turned on or off.
    static func otherSettingChanges(
        _ old: MergedSettings,
        _ new: MergedSettings,
        switched: [String]
    ) -> [ChangeLine] {
        var lines: [ChangeLine] = []
        if old.reporter != new.reporter {
            lines.append("reporter: \(old.reporter ?? "default") → \(new.reporter ?? "default")")
        }
        let keys = Set(old.options.keys).union(new.options.keys)
            .subtracting(old.optionsAboutRules)
            .subtracting(new.optionsAboutRules)
            .union([YAMLConfig.customRulesKey])
        for key in keys.sorted() {
            guard key != YAMLConfig.customRulesKey else {
                lines += customRulesChange(old, new, switched: switched)
                continue
            }
            switch (old.options[key], new.options[key]) {
            case let (oldNode?, newNode?) where !sameValue(oldNode, newNode):
                if let oldScalar = oldNode.scalar?.string, let newScalar = newNode.scalar?.string {
                    lines.append("\(key): \(oldScalar) → \(newScalar)")
                } else {
                    lines.append("\(key) changed")
                }

            case (nil, _?):
                lines.append("\(key) added")

            case (_?, nil):
                lines.append("\(key) removed")

            default:
                break
            }
        }
        return lines
    }

    /// The line about `custom_rules`, if there is one. The rules count wherever they are defined, so moving one to a
    /// parent config changes nothing. Where only the linked configs change, a rule that starts or stops is listed as
    /// that alone.
    private static func customRulesChange(
        _ old: MergedSettings,
        _ new: MergedSettings,
        switched: [String]
    ) -> [ChangeLine] {
        let changed = Set(old.customRules.keys).union(new.customRules.keys).filter {
            !same(old.customRules[$0], new.customRules[$0])
        }
        guard !changed.isEmpty else { return [] }
        let key = YAMLConfig.customRulesKey
        if same(old.options[key], new.options[key]) {
            let unlisted = changed.subtracting(switched)
            // SwiftLint has none from a file it ignores. One that starts or stops with the file is listed by name.
            let isOneWithoutAny = old.customRules.isEmpty || new.customRules.isEmpty
            guard unlisted.contains(where: {
                isOneWithoutAny || (old.customRules[$0] != nil && new.customRules[$0] != nil)
            }) else { return [] }
        }
        if old.customRules.isEmpty { return ["\(key) added"] }
        return ["\(key) \(new.customRules.isEmpty ? "removed" : "changed")"]
    }

    private static func same(_ lhs: Node?, _ rhs: Node?) -> Bool {
        guard let lhs, let rhs else { return lhs == nil && rhs == nil }
        return sameValue(lhs, rhs)
    }

    /// Whether two settings the engine doesn't model hold the same value, whatever order their
    /// keys are written in. Comparing the nodes themselves counts key order.
    private static func sameValue(_ lhs: Node, _ rhs: Node) -> Bool {
        guard let left = try? YAMLConfigurationEngine.nodeToAny(lhs),
              let right = try? YAMLConfigurationEngine.nodeToAny(rhs) else { return lhs == rhs }
        return LayoutPreservingEdit.sameValue(left, right)
    }
}
