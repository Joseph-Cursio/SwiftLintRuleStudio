//
//  ConfigChangeSummaryIgnoredFileTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The change summary of a file SwiftLint ignores, because only_rules clashes with another
//  list: SwiftLint runs its default rules for it, and takes nothing else from it (issue #175).
//

@testable import SwiftLintRuleStudioCore
import Testing

struct ConfigChangeSummaryIgnoredFileTests {
    private static let ignoredBefore = "SwiftLint ignored the file before, since only_rules clashed with another "
        + "list, and ran its default rules"

    private static let catalog = [
        rule("force_cast"), rule("line_length"), rule("todo"), rule("custom_rules"),
        rule("empty_count", isOptIn: true), rule("unused_import", isOptIn: true, isAnalyzer: true),
    ]

    private static func rule(_ identifier: String, isOptIn: Bool = false, isAnalyzer: Bool = false) -> Rule {
        Rule(
            id: identifier, name: identifier, description: "", category: .lint,
            isOptIn: isOptIn, isAnalyzer: isAnalyzer
        )
    }

    /// The summary of the repair of `yaml`.
    private func repairSummary(_ yaml: String, knownRules: [Rule] = catalog) throws -> ConfigChangeSummary {
        let config = try YAMLConfigurationEngine.parse(yaml)
        #expect(config.hasOnlyRulesConflict)
        return ConfigChangeSummary(from: config, to: config.normalizedRuleLists(), knownRules: knownRules)
    }

    @Test("a repair turns off the default rules that only_rules leaves out")
    func repairTurnsOffDefaultRules() throws {
        let changes = try repairSummary("only_rules: [force_cast]\nopt_in_rules: [empty_count]\n")

        #expect(changes == ConfigChangeSummary(
            turnedOn: ["empty_count"],
            turnedOff: ["line_length", "todo"],
            otherChanges: ["\(Self.ignoredBefore). Now it runs only the 2 rules that only_rules lists"]
        ))
    }

    @Test("without the catalog, only the rules the file names are listed, each of the kind its list is for")
    func repairWithoutCatalog() throws {
        let changes = try repairSummary(
            "only_rules: [force_cast, todo]\nopt_in_rules: [empty_count]\ndisabled_rules: [todo]\n",
            knownRules: []
        )

        #expect(changes.turnedOn == ["empty_count"])
        #expect(changes.turnedOff == ["todo"])
    }

    @Test("a preview's summary says the same once the catalog is known")
    func diffKnowingTheCatalog() throws {
        let config = try YAMLConfigurationEngine.parse("only_rules: [force_cast]\nopt_in_rules: [empty_count]\n")
        let diff = YAMLConfigurationEngine.diff(from: config, to: config.normalizedRuleLists()).knowing(Self.catalog)

        #expect(diff.changes?.turnedOn == ["empty_count"])
        #expect(diff.changes?.turnedOff == ["line_length", "todo"])
    }

    @Test("an analyzer rule the repair keeps starts to run, and a disabled one doesn't")
    func analyzerRules() throws {
        let kept = try repairSummary(
            "only_rules: [force_cast]\nopt_in_rules: [empty_count]\nanalyzer_rules: [unused_import]\n"
        )
        #expect(kept.turnedOn == ["empty_count", "unused_import"])
        #expect(kept.otherChanges == [
            "\(Self.ignoredBefore). Now it runs only the 3 rules that only_rules and analyzer_rules list",
        ])

        let disabled = try repairSummary(
            "only_rules: [force_cast]\ndisabled_rules: [force_cast, unused_import]\nanalyzer_rules: [unused_import]\n"
        )
        #expect(disabled.turnedOn.isEmpty)
        #expect(disabled.turnedOff == ["line_length", "todo"])
    }

    /// SwiftLint doesn't know a custom rule until it reads the file that defines it.
    @Test("a custom rule doesn't run while the file is ignored", arguments: [true, false])
    func customRules(knowsCatalog: Bool) throws {
        let customRules = "custom_rules:\n  no_print:\n    regex: print\n  no_dump:\n    regex: dump\n"
        let changes = try repairSummary(
            "only_rules: [force_cast, no_print]\ndisabled_rules: [no_dump]\n" + customRules,
            knownRules: knowsCatalog ? Self.catalog : []
        )

        #expect(changes.turnedOn == ["no_print"])
        #expect(!changes.turnedOff.contains("no_dump"))
        #expect(!changes.turnedOff.contains("custom_rules"), "SwiftLint read no custom rule before")
        #expect(changes.otherChanges.contains("custom_rules added"))
    }

    /// The first is the example of issue #191.
    @Test("the custom rules that only_rules starts through custom_rules are listed", arguments: [
        ("no_print", ["no_dump"]), ("todo", ["no_dump", "no_print"]),
    ])
    func customRulesInOnlyRules(disabled: String, started: [String]) throws {
        for knownRules in [Self.catalog, []] {
            let changes = try repairSummary(
                "only_rules: [force_cast, custom_rules]\ndisabled_rules: [\(disabled)]\n"
                    + "custom_rules:\n  no_print:\n    regex: print\n  no_dump:\n    regex: dump\n",
                knownRules: knownRules
            )

            #expect(changes.turnedOn == started)
            #expect(changes.customRules == Set(started))
        }
    }

    /// `team_rule` and `old_team_rule` are a linked config's, which the summary doesn't read, and SwiftLint
    /// removed `anyobject_protocol`.
    @Test("a rule the installed SwiftLint doesn't have wasn't running while the file was ignored")
    func rulesSwiftLintDoesNotHave() throws {
        let changes = try repairSummary(
            "child_config: shared.yml\nonly_rules: [force_cast, team_rule]\n"
                + "disabled_rules: [old_team_rule, anyobject_protocol]\n"
        )

        #expect(changes.turnedOn == ["team_rule"])
        #expect(changes.turnedOff == ["line_length", "todo"])
    }

    @Test("settings of a rule that runs either way count as changed, and those of a rule turned off don't")
    func settings() throws {
        let changes = try repairSummary(
            "force_cast: warning\nline_length: 160\nonly_rules: [force_cast]\ndisabled_rules: [todo]\n"
        )

        #expect(changes.settingsChanged == [.init(ruleId: "force_cast", details: ["severity: default → warning"])])
        #expect(changes.turnedOff == ["line_length", "todo"])
    }

    @Test("replacing an ignored file with one that has no only_rules says why the rest takes effect")
    func ignoredFileReplaced() throws {
        let changes = ConfigChangeSummary(
            from: try YAMLConfigurationEngine.parse("only_rules: [force_cast]\ndisabled_rules: [todo]\n"),
            to: try YAMLConfigurationEngine.parse("disabled_rules: [todo]\n"),
            knownRules: Self.catalog
        )

        #expect(changes == ConfigChangeSummary(turnedOff: ["todo"], otherChanges: ["\(Self.ignoredBefore)"]))
    }

    @Test("a file SwiftLint starts to ignore loses everything it set")
    func fileStartsToBeIgnored() throws {
        let changes = ConfigChangeSummary(
            from: try YAMLConfigurationEngine.parse("strict: true\nopt_in_rules: [all]\ndisabled_rules: [todo]\n"),
            to: try YAMLConfigurationEngine.parse(
                "strict: true\nonly_rules: [force_cast]\nopt_in_rules: [all]\ndisabled_rules: [todo]\n"
            ),
            knownRules: Self.catalog
        )

        #expect(changes == ConfigChangeSummary(
            turnedOn: ["todo"],
            turnedOff: ["empty_count"],
            otherChanges: [
                "SwiftLint ignores the file now, since only_rules clashes with another list, "
                    + "and runs its default rules",
                "strict removed",
            ]
        ))
    }

    @Test("a file that lists a rule twice isn't ignored, so its repair changes nothing")
    func listedTwice() throws {
        let config = try YAMLConfigurationEngine.parse(
            "only_rules: [force_cast, unused_import]\nanalyzer_rules: [unused_import]\n"
        )
        let changes = ConfigChangeSummary(
            from: config, to: config.normalizedRuleLists(), knownRules: Self.catalog
        )

        #expect(config.normalizedRuleLists() != config)
        #expect(changes.isEmpty)
    }
}
