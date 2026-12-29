//
//  CustomRulesImportMergeTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Merge in Import Config, where the file has only_rules and the import disables custom rules (issues #191 and #361).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

private final class FixedConfigFetcher: URLConfigFetcherProtocol {
    let yaml: String

    init(yaml: String) {
        self.yaml = yaml
    }

    func fetchConfig(from _: URL) throws -> String { yaml }
    func validateURL(_: URL) -> URLValidationResult { .valid }
}

@MainActor
struct CustomRulesImportMergeTests {
    private static let printAndDump = "custom_rules:\n  no_print: {regex: print}\n  no_dump: {regex: dump}\n"

    /// `only_rules` once `imported` is merged into the `.swiftlint.yml` of `files`, as saved and as previewed.
    private static func merging(
        _ imported: String,
        into files: [String: String]
    ) async throws -> (saved: [String]?, previewed: [String]?) {
        let folder = try TestTempDirectory.make("custom-rules-import")
        defer { try? FileManager.default.removeItem(at: folder) }
        for (path, text) in files {
            try text.write(to: folder.appendingPathComponent(path), atomically: true, encoding: .utf8)
        }
        let file = folder.appendingPathComponent(".swiftlint.yml")

        let service = ConfigImportService(fetcher: FixedConfigFetcher(yaml: imported))
        let url = try #require(URL(string: "https://example.com/.swiftlint.yml"))
        let preview = try await service.fetchAndPreview(from: url, currentConfigPath: file)
        try service.applyImport(preview: preview, mode: .merge, to: file)

        let previewed = try YAMLConfigurationEngine.parse(#require(preview.diffs[.merge]).after)
        return try (YAMLConfigurationEngine.loadConfig(at: file).onlyRules, previewed.onlyRules)
    }

    @Test("an import that disables a child_config's custom rule merges as its preview shows")
    func importMerge() async throws {
        let merged = try await Self.merging("disabled_rules: [no_print]\n", into: [
            ".swiftlint.yml": "child_config: child.yml\nonly_rules: [force_cast, custom_rules]\n",
            "child.yml": Self.printAndDump,
        ])
        #expect(merged.previewed == ["force_cast", "no_dump"])
        #expect(merged.saved == merged.previewed)
    }

    @Test("an import that disables custom_rules and all else still turns off what it names")
    func importDisablingEverything() async throws {
        let merged = try await Self.merging("disabled_rules: [custom_rules, force_cast]\n", into: [
            ".swiftlint.yml": "only_rules: [no_print, force_cast]\n" + Self.printAndDump,
        ])
        #expect(merged.previewed == ["no_print"])
        #expect(merged.saved == merged.previewed)
    }
}
