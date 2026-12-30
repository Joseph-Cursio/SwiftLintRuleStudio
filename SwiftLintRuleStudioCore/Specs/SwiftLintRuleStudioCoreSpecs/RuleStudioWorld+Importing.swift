import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// Import Config: what it shows for the config at a URL, and what Merge and Replace do with it.
extension RuleStudioWorld {
    /// Gives the config of `Given a config to import:`, so that no scenario needs the network.
    private struct FixedFetcher: URLConfigFetcherProtocol {
        let yaml: String

        func fetchConfig(from _: URL) -> String {
            yaml
        }

        func validateURL(_: URL) -> URLValidationResult {
            .valid
        }
    }

    private static let source = URL(fileURLWithPath: "/shared/.swiftlint.yml")

    /// What Import Config shows once the user has clicked Fetch.
    func importPreview() async throws -> ConfigImportPreview {
        try await importService().fetchAndPreview(from: Self.source, currentConfigPath: files.config)
    }

    /// `When the user imports it with …`. The user clicks Fetch, chooses the mode and clicks Apply Import.
    func importConfig(_ mode: ImportMode) async throws {
        let preview = try await importPreview()
        let service = try importService()
        try change {
            try service.applyImport(preview: preview, mode: mode, to: files.config)
            if let diff = preview.diffs[mode] { try requireSaved(as: diff) }
            try readBack()
        }
    }

    private func importService() throws -> ConfigImportService {
        guard let configToImport else {
            throw StepFailure("Nothing to import yet: the scenario needs \"Given a config to import:\".")
        }
        return ConfigImportService(fetcher: FixedFetcher(yaml: configToImport))
    }
}
