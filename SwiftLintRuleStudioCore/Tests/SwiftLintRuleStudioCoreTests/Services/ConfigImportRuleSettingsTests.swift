//
//  ConfigImportRuleSettingsTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Merging an import whose rule settings are under a deprecated name, or written as a bare
//  severity (`force_cast: error`). The merge used to copy settings by name: a rule configured
//  under both its names ended up in the file twice, which SwiftLint rejects along with the rest
//  of the file, and a bare severity never arrived.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct ConfigImportRuleSettingsTests {
    nonisolated struct Merge: CustomTestStringConvertible {
        let testDescription: String
        let existing: String
        let imported: String
        let expected: String
    }

    private struct FixedFetcher: URLConfigFetcherProtocol {
        let yaml: String

        func fetchConfig(from _: URL) throws -> String { yaml }

        func validateURL(_: URL) -> URLValidationResult { .valid }
    }

    private static let source = URL(fileURLWithPath: "/imported/.swiftlint.yml")

    /// The file `existing` becomes once `imported` is previewed and merged into it, and the preview.
    private func merged(
        existing: String,
        imported: String
    ) async throws -> (file: String, preview: ConfigImportPreview) {
        let folder = TestTempDirectory.make("importsettings")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(".swiftlint.yml")
        try existing.write(to: file, atomically: true, encoding: .utf8)
        let service = ConfigImportService(fetcher: FixedFetcher(yaml: imported))
        let preview = try await service.fetchAndPreview(from: Self.source, currentConfigPath: file)
        try service.applyImport(preview: preview, mode: .merge, to: file)
        return try (String(contentsOf: file, encoding: .utf8), preview)
    }

    nonisolated static let merges: [Merge] = [
        Merge(
            testDescription: "an old name over the current one",
            existing: "identifier_name:\n  min_length: 2\n",
            imported: "variable_name:\n  min_length: 4\n",
            expected: "identifier_name:\n  min_length: 4\n"
        ),
        Merge(
            testDescription: "the current name over an old one",
            existing: "variable_name:\n  min_length: 2\n",
            imported: "identifier_name:\n  min_length: 4\n",
            expected: "variable_name:\n  min_length: 4\n"
        ),
        Merge(
            testDescription: "a bare severity for a rule with no settings",
            existing: "reporter: json\n",
            imported: "force_cast: error\n",
            expected: "reporter: json\nforce_cast: error\n"
        ),
        Merge(
            testDescription: "values SwiftLint rejects, which set nothing",
            existing: "force_cast: warning\ntodo: error\nfunction_body_length: 40\n",
            imported: "force_cast: 130\ntodo:\n  severity: 3\nfunction_body_length: error\n",
            expected: "force_cast: warning\ntodo: error\nfunction_body_length: 40\n"
        ),
        Merge(
            testDescription: "a quoted switch for a rule that text gives its defaults, or for no rule",
            existing: "line_length: 90\n",
            imported: "line_length: 'true'\nbogus_rule: 'false'\n",
            expected: "line_length: 90\n"
        ),
        Merge(
            testDescription: "one option SwiftLint rejects, or a quoted switch",
            existing: "line_length: 90\ntodo: error\n",
            imported: "line_length:\n  warning: 80\n  ignores_urls: 3\ntodo: 'true'\n",
            expected: "line_length: 90\ntodo: error\n"
        ),
        Merge(
            testDescription: "values SwiftLint rejects, and the engine doesn't model",
            existing: "force_cast: warning\nforce_try: warning\ntodo: error\nfunction_body_length: 40\n",
            imported: "force_cast: abc\nforce_try: 3.5\ntodo: abc\nfunction_body_length: [a]\n",
            expected: "force_cast: warning\nforce_try: warning\ntodo: error\nfunction_body_length: 40\n"
        ),
        Merge(
            testDescription: "text that gives a rule its defaults",
            existing: "line_length: 90\n",
            imported: "line_length: abc\n",
            expected: "line_length: abc\n"
        ),
        Merge(
            testDescription: "the same options as in a block SwiftLint rejects for its severity",
            existing: "todo:\n  severity: 3\n  only: [TODO]\n",
            imported: "todo:\n  only: [TODO]\n",
            expected: "todo:\n  only:\n    - TODO\n"
        ),
        Merge(
            testDescription: "the number that the file has in quotes, which SwiftLint rejects",
            existing: "line_length:\n  warning: \"80\"\n",
            imported: "line_length: 80\n",
            expected: "line_length:\n  warning: 80\n"
        ),
        Merge(
            testDescription: "a bare severity over another",
            existing: "force_cast: warning\n",
            imported: "force_cast: error\n",
            expected: "force_cast: error\n"
        ),
        Merge(
            testDescription: "a bare severity over the same one, with a comment",
            existing: "force_cast: error # agreed\n",
            imported: "force_cast: error\n",
            expected: "force_cast: error # agreed\n"
        ),
        Merge(
            testDescription: "a bare severity over a block under the other name",
            existing: "shorthand_optional_binding:\n  severity: warning\n",
            imported: "if_let_shadowing: error\n",
            expected: "shorthand_optional_binding: error\n"
        ),
        Merge(
            testDescription: "a block over a bare severity under the other name",
            existing: "if_let_shadowing: error\n",
            imported: "shorthand_optional_binding:\n  severity: warning\n",
            expected: "if_let_shadowing:\n  severity: warning\n"
        ),
        Merge(
            testDescription: "both names in the import, where the current one counts",
            existing: "reporter: json\n",
            imported: "if_let_shadowing: warning\nshorthand_optional_binding: error\n",
            expected: "reporter: json\nshorthand_optional_binding: error\n"
        ),
        Merge(
            testDescription: "a rule the import doesn't configure",
            existing: "if_let_shadowing: error\nforce_cast: error\n",
            imported: "force_cast: warning\n",
            expected: "if_let_shadowing: error\nforce_cast: warning\n"
        ),
        Merge(
            testDescription: "a list, which SwiftLint rejects for this rule, over a block under the other name",
            existing: "variable_name:\n  min_length: 2\n",
            imported: "identifier_name: [3, 2]\n",
            expected: "variable_name:\n  min_length: 2\n"
        ),
        Merge(
            testDescription: "a block over limits as a list",
            existing: "line_length: [120, 200]\n",
            imported: "line_length:\n  warning: 100\n",
            expected: "line_length:\n  warning: 100\n"
        ),
        Merge(
            testDescription: "a rule set to false, which SwiftLint can't read",
            existing: "force_cast: warning\n",
            imported: "force_cast: false\n",
            expected: "force_cast: warning\n"
        ),
        Merge(
            testDescription: "a rule set to false that the import disables too",
            existing: "force_cast: warning\n",
            imported: "disabled_rules:\n  - force_cast\nforce_cast: false\n",
            expected: "disabled_rules:\n  - force_cast\n"
        ),
        Merge(
            testDescription: "an empty block, which SwiftLint can't read",
            existing: "force_cast: warning\n",
            imported: "force_cast: {}\n",
            expected: "force_cast: warning\n"
        ),
        Merge(
            testDescription: "an import beside the user's own custom rules",
            existing: "custom_rules:\n  no_print:\n    regex: print\n",
            imported: "force_cast: error\n",
            expected: "custom_rules:\n  no_print:\n    regex: print\nforce_cast: error\n"
        ),
    ]

    @Test("The preview names the rules whose values SwiftLint rejects")
    func rejectedValuesAreNamed() async throws {
        let preview = try await merged(
            existing: "force_cast: warning\n",
            imported: "force_cast: 130\nforce_try: abc\ntodo:\n  severity: 3\n  only: [TODO]\nline_length: abc\n"
        ).preview
        #expect(preview.validationErrors.contains {
            $0.hasPrefix("SwiftLint can't read the settings of force_cast, force_try, todo, so")
        })
    }

    @Test("An import's settings replace the rule's, once, under the name the file has", arguments: merges)
    func importedSettingsReplaceTheRules(merge: Merge) async throws {
        #expect(try await merged(existing: merge.existing, imported: merge.imported).file == merge.expected)
    }

    @Test("The preview's changes for Merge are the ones the file gets", arguments: merges)
    func previewShowsWhatTheMergeChanges(merge: Merge) async throws {
        let result = try await merged(existing: merge.existing, imported: merge.imported)
        let before = try YAMLConfigurationEngine.parse(merge.existing)
        let after = try YAMLConfigurationEngine.parse(result.file)
        #expect(result.preview.diffs[.merge]?.changes == ConfigChangeSummary(from: before, to: after))
    }

    @Test("An import of nothing but a bare severity isn't called empty")
    func bareSeverityIsNotEmpty() async throws {
        let service = ConfigImportService(fetcher: FixedFetcher(yaml: "force_cast: error\n"))
        let preview = try await service.fetchAndPreview(from: Self.source, currentConfigPath: nil)
        #expect(preview.validationErrors.isEmpty)
    }
}
