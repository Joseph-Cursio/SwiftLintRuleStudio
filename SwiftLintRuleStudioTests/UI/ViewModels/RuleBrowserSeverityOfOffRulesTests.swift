//
//  RuleBrowserSeverityOfOffRulesTests.swift
//  SwiftLintRuleStudioTests
//
//  Set Severity skips the rules that are off, and says so (issue #150). It used to write their
//  settings, which SwiftLint warns about on every run.
//

import SwiftLintCLIBackend
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing
import ViewInspector

@MainActor
struct RuleBrowserSeverityOfOffRulesTests {
    private static let rules = [
        RuleDetailViewModelTestHelpers.createTestRule(id: "empty_count", isOptIn: true),
        RuleDetailViewModelTestHelpers.createTestRule(id: "force_cast", isOptIn: false),
        RuleDetailViewModelTestHelpers.createTestRule(id: "todo", isOptIn: false),
    ]

    /// The Rule Browser after setting `selected` to error over a file that turns `todo` off.
    private func setToError(_ selected: Set<String>, viewModel: RuleBrowserViewModel) throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: "disabled_rules:\n  - todo\n")
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        viewModel.selectedRuleIds = selected
        viewModel.setSeverityForSelected(.error, yamlEngine: YAMLConfigurationEngine(configPath: configPath))
    }

    private func makeViewModel() -> RuleBrowserViewModel {
        let cacheManager = CacheManager()
        let registry = RuleRegistry(
            swiftLintCLI: SwiftLintCLIActor(cacheManager: cacheManager),
            cacheManager: cacheManager
        )
        registry.setRulesForTesting(Self.rules)
        return RuleBrowserViewModel(ruleRegistry: registry)
    }

    @Test("Rules that are off are left out of the preview, which names them")
    func skipsRulesThatAreOff() throws {
        let viewModel = makeViewModel()
        try setToError(["empty_count", "force_cast", "todo"], viewModel: viewModel)

        #expect(viewModel.bulkDiff?.after == "disabled_rules:\n  - todo\nforce_cast:\n  severity: error\n")
        #expect(viewModel.bulkNote == "2 rules are off, so their severity won't be set: empty_count, todo")
        #expect(viewModel.bulkOperationError == nil)
    }

    @Test("With only rules that are off selected, there is no preview, and the alert says why")
    func refusesWhenEveryRuleIsOff() throws {
        let viewModel = makeViewModel()
        try setToError(["todo"], viewModel: viewModel)

        #expect(viewModel.bulkDiff == nil)
        #expect(viewModel.bulkNote == nil)
        #expect(viewModel.bulkOperationError?.hasPrefix("todo is off, so its severity can't be set.") == true)
    }

    @Test("The next change doesn't keep the note")
    func forgetsTheNote() throws {
        let viewModel = makeViewModel()
        try setToError(["force_cast", "todo"], viewModel: viewModel)
        #expect(viewModel.bulkNote == "1 rule is off, so its severity won't be set: todo")

        try setToError(["force_cast"], viewModel: viewModel)

        #expect(viewModel.bulkDiff != nil)
        #expect(viewModel.bulkNote == nil)
    }

    @Test("A long list of rules is cut short")
    func cutsLongLists() {
        let ruleIds = ["one", "two", "three", "four", "five"]

        #expect(SkippedRulesMessage.someSkipped(ruleIds).hasSuffix(": one, two, three, four, five"))
        #expect(
            SkippedRulesMessage.someSkipped(ruleIds + ["six", "seven"])
                == "7 rules are off, so their severity won't be set: one, two, three, four, five and 2 more"
        )
    }

    @Test("The preview shows the note")
    func previewShowsTheNote() throws {
        let diff = YAMLConfigurationEngine.ConfigDiff(
            addedRules: [], removedRules: [], modifiedRules: ["force_cast"], before: "", after: ""
        )
        let preview = ConfigDiffPreviewView(diff: diff, ruleName: "2 rules", note: "todo is off") {} onCancel: {}

        #expect(try preview.inspect().find(text: "todo is off").string() == "todo is off")
    }
}
