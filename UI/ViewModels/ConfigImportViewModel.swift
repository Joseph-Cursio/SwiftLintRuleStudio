//
//  ConfigImportViewModel.swift
//  SwiftLintRuleStudio
//
//  View model for importing configs from URLs
//

import Foundation
import Observation
import SwiftLintRuleStudioCore

@MainActor
@Observable
class ConfigImportViewModel {
    var urlString: String = ""
    var preview: ConfigImportPreview?
    var importMode: ImportMode = .merge
    var isFetching: Bool = false
    var isImporting: Bool = false
    var error: Error?
    var importComplete: Bool = false

    /// What Apply Import would change in the project's file, in the chosen mode.
    var diff: YAMLConfigurationEngine.ConfigDiff? {
        preview?.diffs[importMode]
    }

    /// The in-flight preview fetch, if any. Cancelled and replaced on
    /// re-invocation so a superseded fetch cannot overwrite the newer one's result.
    @ObservationIgnored private(set) var fetchTask: Task<Void, Never>?

    private let importService: ConfigImportServiceProtocol
    private let configPath: URL?

    init(importService: ConfigImportServiceProtocol, configPath: URL?) {
        self.importService = importService
        self.configPath = configPath
    }

    func fetchPreview() {
        // Whatever the link leads to, what is on screen is about the last one.
        fetchTask?.cancel()
        isFetching = false
        error = nil
        preview = nil
        importComplete = false

        let url: URL
        do {
            url = try URLConfigFetcher.url(from: urlString)
        } catch {
            self.error = error
            return
        }
        isFetching = true

        fetchTask = Task {
            do {
                let fetched = try await importService.fetchAndPreview(from: url, currentConfigPath: configPath)
                // Superseded by a newer fetch — leave the newer run's state alone.
                guard !Task.isCancelled else { return }
                preview = fetched
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error
            }
            guard !Task.isCancelled else { return }
            isFetching = false
        }
    }

    func applyImport() {
        guard let preview, let configPath else { return }

        isImporting = true
        error = nil

        do {
            try importService.applyImport(preview: preview, mode: importMode, to: configPath)
            importComplete = true
            // The rest of the app re-reads the file — the rule-lists banner among them.
            NotificationCenter.default.post(
                name: .ruleConfigurationDidChange,
                object: nil,
                userInfo: ["import": true]
            )
        } catch {
            self.error = error
        }
        isImporting = false
    }
}
