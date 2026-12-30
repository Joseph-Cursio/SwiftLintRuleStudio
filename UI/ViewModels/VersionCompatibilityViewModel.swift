//
//  VersionCompatibilityViewModel.swift
//  SwiftLintRuleStudio
//
//  View model for version compatibility checking
//

import Foundation
import Observation
import SwiftLintCLISeam
import SwiftLintRuleStudioCore

@MainActor
@Observable
class VersionCompatibilityViewModel {
    var report: CompatibilityReport?
    var isChecking: Bool = false
    var error: Error?
    var currentVersion: String?
    /// The renames being made, reviewed before they are saved.
    let preview = ConfigChangePreview(name: "the renamed rules")

    /// The in-flight compatibility check, if any. Cancelled and replaced on
    /// re-invocation so a superseded run cannot overwrite the newer one's result.
    @ObservationIgnored private(set) var checkTask: Task<Void, Never>?

    private let checker: VersionCompatibilityCheckerProtocol
    private let swiftLintCLI: SwiftLintCLIProtocol
    let configPath: URL?

    init(
        checker: VersionCompatibilityCheckerProtocol,
        swiftLintCLI: SwiftLintCLIProtocol,
        configPath: URL?
    ) {
        self.checker = checker
        self.swiftLintCLI = swiftLintCLI
        self.configPath = configPath
    }

    func checkCompatibility() {
        guard let configPath else {
            error = YAMLConfigError.fileNotFound
            return
        }

        checkTask?.cancel()
        isChecking = true
        error = nil
        report = nil

        checkTask = Task {
            do {
                let version = try await swiftLintCLI.getVersion()
                // Superseded by a newer check — leave the newer run's state alone.
                guard !Task.isCancelled else { return }

                // NOTE: loading a config does synchronous file I/O, an existing design
                // constraint of the Core layer's @MainActor isolation. Avoid heavy configs.
                let config = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: configPath)

                currentVersion = version
                report = checker.checkCompatibility(config: config, swiftLintVersion: version)
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error
            }
            guard !Task.isCancelled else { return }
            isChecking = false
        }
    }

    /// Shows what renaming the rule would change in the file, before anything is saved.
    func previewRenaming(_ rule: RenamedRuleInfo) {
        previewRenaming([rule])
    }

    /// The same for every renamed rule in the report, in one save.
    func previewAllFixes() {
        guard let report else { return }
        previewRenaming(report.renamedRules)
    }

    private func previewRenaming(_ renamed: [RenamedRuleInfo]) {
        guard let configPath, !renamed.isEmpty else { return }
        do {
            try preview.show { [weak self] in
                try Self.prepareRenaming(renamed, in: configPath) { self?.checkCompatibility() }
            }
        } catch {
            self.error = error
        }
    }

    /// What the renames would write, to review first.
    private static func prepareRenaming(
        _ renamed: [RenamedRuleInfo],
        in configPath: URL,
        onRenamed: @escaping () -> Void
    ) throws -> PreparedConfigChange {
        guard FileManager.default.fileExists(atPath: configPath.path) else { throw YAMLConfigError.fileNotFound }
        let current = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: configPath)
        var config = current
        for rule in renamed {
            // The rule configurations and all four rule lists, as the migration assistant does.
            config.renameRule(rule.oldRuleId, to: rule.newRuleId)
        }
        // Saving a file SwiftLint rejects is refused, so say so before the preview rather than after.
        guard !config.hasOnlyRulesConflict else { throw YAMLConfigError.onlyRulesConflict }
        let diff = YAMLConfigurationEngine.diff(from: current, to: config, savedTo: configPath)
        return PreparedConfigChange(
            diff: diff,
            note: diff.before == diff.after ? "Your .swiftlint.yml has the new names already." : nil,
            isNeeded: diff.before != diff.after,
            whenNotNeeded: onRenamed
        ) { [config] in
            try YAMLConfigurationEngine.save(config, to: configPath)
            NotificationCenter.default.post(
                name: .ruleConfigurationDidChange,
                object: nil,
                userInfo: ["renamedRuleIds": renamed.map(\.newRuleId)]
            )
            onRenamed()
        }
    }
}
