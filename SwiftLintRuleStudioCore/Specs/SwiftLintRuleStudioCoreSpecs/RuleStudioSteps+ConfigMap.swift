import Gherkin
import SwiftLintRuleStudioCore

/// The steps about the Config Map.
extension RuleStudioSteps {
    static func defineConfigMap(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the file {word}:") { @MainActor world, context in
            try world.files.write(context.docString().content + "\n", to: context.arguments[0].text)
        }
        try registry.define("the Config Map lists these folders:") { @MainActor world, context in
            try checkRows(
                world.configMapRows().map { [$0.displayName, notes(in: $0)] },
                against: context.dataTable(),
                columns: ["folder", "notes"],
                what: "The Config Map"
            )
        }
        try registry.define("the layer chain for {word} is {string}") { @MainActor world, context in
            let chain = try world.configMap(for: context.arguments[0].text).layerChainLabels
            try expectEqual(chain.joined(separator: " ▸ "), context.arguments[1].text, what: "The layer chain")
        }
        try registry.define("the Config Map shows these settings for {word}:") { @MainActor world, context in
            let display = try world.configMap(for: context.arguments[0].text)
            try checkRows(
                display.ruleRows.map { [$0.ruleIdentifier, $0.state, $0.detail ?? "", $0.setBy] },
                against: context.dataTable(),
                columns: ["rule", "state", "detail", "set by"],
                what: "The Config Map"
            )
        }
        try registry.define("the Config Map says about {word}:") { @MainActor world, context in
            let display = try world.configMap(for: context.arguments[0].text)
            try checkRows(
                notices(in: display).map { [$0] },
                against: context.dataTable(),
                columns: ["notice"],
                what: "The Config Map"
            )
        }
        try registry.define("the Config Map has nothing to say about {word}") { @MainActor world, context in
            let display = try world.configMap(for: context.arguments[0].text)
            try expectNoRows(notices(in: display).map { [$0] }, what: "The Config Map")
        }
        try defineCustomRuleWarnings(in: &registry)
    }

    /// The warning above the notices, which `CustomRuleConflictBanner` shows.
    private static func defineCustomRuleWarnings(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define(
            "the Config Map warns that these custom rules in {word} have a SwiftLint rule's name:"
        ) { @MainActor world, context in
            try checkRows(
                world.customRulesNamedLikeOthers(in: context.arguments[0].text).map { [$0] },
                against: context.dataTable(),
                columns: ["rule"],
                what: "The Config Map's warning"
            )
        }
        try registry.define("the Config Map warns about no custom rule in {word}") { @MainActor world, context in
            let rules = try world.customRulesNamedLikeOthers(in: context.arguments[0].text)
            try expectNoRows(rules.map { [$0] }, what: "The Config Map's warning")
        }
    }

    /// What a folder's row says besides its name, in the order and the words `ConfigTreeRowView` gives VoiceOver.
    private static func notes(in row: ConfigTreeRow) -> String {
        let pullsIn = row.pullsIn.isEmpty ? nil : "pulls in \(row.pullsIn.joined(separator: ", "))"
        return [
            row.badge,
            row.isNotInEffect ? "not in effect" : nil,
            row.replaces.map { "replaces \($0)" },
            pullsIn,
            row.hasIneffectiveExclusions ? "ineffective exclusions" : nil,
        ].compactMap(\.self).joined(separator: ", ")
    }

    /// The notices above a folder's settings, in the order `ResolvedConfigInspectorView` has them.
    private static func notices(in display: ResolvedConfigDisplay) -> [String] {
        [
            display.ignoredRootNotice,
            display.unknownRulesNotice,
            display.inheritsNotice,
            display.skippedNotice,
            display.unreadNotice,
            display.onlyRulesNotice,
            display.excludedNotice,
        ].compactMap(\.self)
    }
}
