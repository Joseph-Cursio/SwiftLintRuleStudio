//
//  MigrationAssistantViewModel.swift
//  SwiftLintRuleStudio
//
//  View model for the migration assistant
//

import Foundation
import Observation
import SwiftLintCLISeam
import SwiftLintRuleStudioCore

enum MigrationError: LocalizedError {
    case noPreviousVersion

    var errorDescription: String? {
        switch self {
        case .noPreviousVersion:
            return "Please enter the previous SwiftLint version you are migrating from."
        }
    }
}

@MainActor
@Observable
class MigrationAssistantViewModel {
    var currentVersion: String?
    var previousVersion: String = ""
    var migrationPlan: MigrationPlan?
    var previewDiff: YAMLConfigurationEngine.ConfigDiff?
    /// Whether applying the previewed plan rewrites the file. Renaming an alias inside a rule
    /// list changes nothing SwiftLint checks, so the diff reports no change, yet the plan's
    /// rename still has to be written to take effect.
    var previewRewritesConfig: Bool {
        guard let previewDiff else { return false }
        return previewDiff.hasChanges || previewDiff.before != previewDiff.after
    }
    var isDetecting: Bool = false
    var isMigrating: Bool = false
    var error: Error?
    var migrationComplete: Bool = false

    /// The in-flight migration detection, if any. Cancelled and replaced on
    /// re-invocation so a superseded run cannot overwrite the newer one's result.
    @ObservationIgnored private(set) var detectTask: Task<Void, Never>?

    private let assistant: MigrationAssistantProtocol
    private let swiftLintCLI: SwiftLintCLIProtocol
    let configPath: URL?

    init(
        assistant: MigrationAssistantProtocol,
        swiftLintCLI: SwiftLintCLIProtocol,
        configPath: URL?
    ) {
        self.assistant = assistant
        self.swiftLintCLI = swiftLintCLI
        self.configPath = configPath
    }

    func detectMigrations() {
        guard !previousVersion.isEmpty else {
            error = MigrationError.noPreviousVersion
            return
        }
        guard let configPath else {
            error = YAMLConfigError.fileNotFound
            return
        }

        detectTask?.cancel()
        isDetecting = true
        error = nil
        migrationPlan = nil
        previewDiff = nil
        migrationComplete = false

        detectTask = Task {
            do {
                let version = try await swiftLintCLI.getVersion()
                // Superseded by a newer detection — leave the newer run's state alone.
                guard !Task.isCancelled else { return }

                let config = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: configPath)

                currentVersion = version
                migrationPlan = assistant.detectMigrations(
                    config: config,
                    fromVersion: previousVersion,
                    toVersion: version
                )
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error
            }
            guard !Task.isCancelled else { return }
            isDetecting = false
        }
    }

    func previewChanges() {
        guard let configPath,
              let plan = migrationPlan else { return }

        do {
            let current = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: configPath)
            var config = current

            assistant.applyMigration(plan, to: &config)
            // Saving a file SwiftLint rejects is refused, so say so before the preview
            // rather than after it has been approved. The migration can settle the clash itself.
            guard !config.hasOnlyRulesConflict else {
                self.error = YAMLConfigError.onlyRulesConflict
                return
            }
            previewDiff = YAMLConfigurationEngine.diff(from: current, to: config, savedTo: configPath)
        } catch {
            self.error = error
        }
    }

    func applyMigration() {
        guard let configPath,
              let plan = migrationPlan else { return }

        isMigrating = true
        error = nil

        do {
            var config = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: configPath)

            assistant.applyMigration(plan, to: &config)
            try YAMLConfigurationEngine.save(config, to: configPath)

            migrationComplete = true
            NotificationCenter.default.post(
                name: .ruleConfigurationDidChange,
                object: nil,
                userInfo: ["migration": true]
            )
        } catch {
            self.error = error
        }
        isMigrating = false
    }
}
