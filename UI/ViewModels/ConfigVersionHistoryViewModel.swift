//
//  ConfigVersionHistoryViewModel.swift
//  SwiftLintRuleStudio
//
//  ViewModel for browsing and restoring configuration version history
//

import Foundation
import Observation
import SwiftLintRuleStudioCore

/// Some backups in the project folder couldn't be sent to the Trash, so they were left there.
struct LegacyBackupsNotMovedError: LocalizedError {
    let count: Int

    var errorDescription: String? {
        let backups = count == 1 ? "1 backup" : "\(count) backups"
        return "\(backups) couldn't be moved to the Trash, so \(count == 1 ? "it is" : "they are") "
            + "still in the project folder. Nothing was lost."
    }
}

@MainActor
@Observable
class ConfigVersionHistoryViewModel {
    var backups: [ConfigBackup] = []
    /// The configuration as it is now, listed above the backups so any backup can be compared
    /// with it. Nil when there's no file.
    private(set) var current: ConfigBackup?
    /// The "before" side of a comparison: badge 1.
    var selectedBackup: ConfigBackup?
    /// The "after" side of a comparison: badge 2. Restoring restores this one.
    var comparisonBackup: ConfigBackup?
    var currentDiff: YAMLConfigurationEngine.ConfigDiff?
    var isLoading: Bool = false
    var error: Error?
    var showError: Bool {
        get { error != nil }
        set { if !newValue { error = nil } }
    }
    /// The version being restored, reviewed before it replaces the configuration.
    let restorePreview = ConfigChangePreview(name: "the version being restored")
    /// Backups an earlier version left in the project folder, beside the configuration.
    var legacyBackupCount: Int = 0
    /// The folder the app keeps this configuration's backups in, once it exists.
    var backupsFolder: URL?

    private let service: ConfigVersionHistoryServiceProtocol
    let configPath: URL?

    init(service: ConfigVersionHistoryServiceProtocol, configPath: URL?) {
        self.service = service
        self.configPath = configPath
    }

    func loadBackups() {
        guard let configPath else {
            backups = []
            current = nil
            return
        }
        isLoading = true
        backups = service.listBackups(for: configPath)
        current = Self.currentEntry(at: configPath)
        legacyBackupCount = service.legacyBackupCount(for: configPath)
        backupsFolder = service.backupsFolder(for: configPath).flatMap { folder in
            FileManager.default.fileExists(atPath: folder.path) ? folder : nil
        }
        isLoading = false
        reconcileComparison()
    }

    /// Keeps an open comparison true to what was just loaded: the current configuration may
    /// have changed, and a backup may have been pruned.
    private func reconcileComparison() {
        let sides = [selectedBackup, comparisonBackup].compactMap(\.self)
        guard !sides.isEmpty else { return }
        let stillThere = sides.allSatisfy { side in
            side.id == current?.id || backups.contains { $0.id == side.id }
        }
        guard stillThere else {
            clearComparison()
            return
        }
        if let current {
            if selectedBackup?.id == current.id { selectedBackup = current }
            if comparisonBackup?.id == current.id { comparisonBackup = current }
        }
        // A diff that can't be worked out again — the file may no longer parse — is cleared
        // rather than left describing what the file used to say.
        if !refreshDiff() {
            clearComparison()
        }
    }

    func isCurrent(_ backup: ConfigBackup) -> Bool {
        backup.id == current?.id
    }

    /// How a version is named in the comparison header and labels.
    func label(for backup: ConfigBackup) -> String {
        isCurrent(backup) ? "Current" : backup.formattedDate
    }

    /// The restore button's title for this comparison, naming which side it brings back: the
    /// "after" side. Nil when there's nothing to restore — no comparison, or the current
    /// configuration on the "after" side.
    var restoreLabel: String? {
        guard let before = selectedBackup, let after = comparisonBackup,
              before.id != after.id, !isCurrent(after) else { return nil }
        // The current configuration is the latest state whatever its file date says, so any
        // backup restored over it is the older version.
        if isCurrent(before) { return "Restore Older Version" }
        return after.timestamp < before.timestamp ? "Restore Older Version" : "Restore Newer Version"
    }

    /// Reverses the comparison, so the Summary reads the other way and the restore button
    /// brings back the other version.
    func swapComparison() {
        guard let configPath, let before = selectedBackup, let after = comparisonBackup else { return }
        // Diff first, so a failure leaves the comparison as it was rather than half swapped.
        do {
            currentDiff = try service.diffBetween(after, before, of: configPath)
            selectedBackup = after
            comparisonBackup = before
        } catch {
            self.error = error
        }
    }

    /// Moves the backups an earlier version left in the project folder into the app's store.
    /// The originals go to the Trash, so the project folder holds only the configuration.
    func moveLegacyBackups() {
        guard let configPath else { return }
        do {
            _ = try service.moveLegacyBackups(for: configPath)
            error = nil
        } catch {
            self.error = error
        }
        loadBackups()
        // A backup that couldn't go to the Trash stays put rather than being lost, and the
        // service says nothing about it; without this the button would just appear to do nothing.
        if error == nil, legacyBackupCount > 0 {
            error = LegacyBackupsNotMovedError(count: legacyBackupCount)
        }
    }

    func selectForComparison(_ backup: ConfigBackup) {
        if comparisonBackup == nil, selectedBackup?.id == backup.id {
            // A second click on the only selected version deselects it, rather than comparing it
            // with itself.
            selectedBackup = nil
        } else if selectedBackup == nil {
            selectedBackup = backup
        } else if comparisonBackup == nil {
            comparisonBackup = backup
            generateDiff()
        } else {
            // Reset and start new selection
            selectedBackup = backup
            comparisonBackup = nil
            currentDiff = nil
        }
    }

    func clearComparison() {
        selectedBackup = nil
        comparisonBackup = nil
        currentDiff = nil
    }

    /// Shows what restoring the version would change in the file as it is now. Nothing is written yet.
    func previewRestore(_ backup: ConfigBackup) {
        guard let configPath else { return }
        do {
            try restorePreview.show { [weak self, service] in
                let diff = try service.diffRestoring(backup, over: configPath)
                return PreparedConfigChange(
                    diff: diff,
                    note: Self.restoreNote(for: backup, over: configPath, showing: diff),
                    isNeeded: diff.before != diff.after
                ) {
                    try service.restoreBackup(backup, to: configPath)
                    self?.didRestore()
                }
            }
        } catch {
            self.error = error
        }
    }

    private static func restoreNote(
        for backup: ConfigBackup,
        over configPath: URL,
        showing diff: YAMLConfigurationEngine.ConfigDiff
    ) -> String {
        guard diff.before != diff.after else {
            return "Your .swiftlint.yml is the same as the version from \(backup.formattedDate)."
        }
        var note = "This restores the version from \(backup.formattedDate)."
        note += FileManager.default.fileExists(atPath: configPath.path)
            ? " Version History keeps the current file."
            : " The project has no .swiftlint.yml now, so this creates it."
        guard diff.changes == nil else { return note }
        return note + " One of the two versions can't be read as a configuration, so only the text is compared."
    }

    private func didRestore() {
        error = nil
        // The current configuration just changed, so a comparison with it is out of date.
        clearComparison()
        // Reload backups list (new safety backup was created)
        loadBackups()
        NotificationCenter.default.post(
            name: .configurationDidRestore,
            object: nil
        )
    }

    func pruneOld(keepCount: Int = 10) {
        guard let configPath else { return }
        do {
            try service.pruneOldBackups(for: configPath, keepCount: keepCount)
            loadBackups()
        } catch {
            self.error = error
        }
    }

    /// Orders a new pair before → after: the current configuration first, so the backup is what
    /// a restore would bring back; otherwise the older version first.
    private func generateDiff() {
        guard let first = selectedBackup,
              let second = comparisonBackup else { return }

        let firstIsBefore = isCurrent(first) || (!isCurrent(second) && first.timestamp <= second.timestamp)
        selectedBackup = firstIsBefore ? first : second
        comparisonBackup = firstIsBefore ? second : first
        refreshDiff()
    }

    /// False when the diff couldn't be worked out; `error` then says why.
    @discardableResult
    private func refreshDiff() -> Bool {
        guard let configPath, let before = selectedBackup, let after = comparisonBackup else { return true }
        do {
            currentDiff = try service.diffBetween(before, after, of: configPath)
            return true
        } catch {
            self.error = error
            return false
        }
    }

    private static func currentEntry(at configPath: URL) -> ConfigBackup? {
        guard FileManager.default.fileExists(atPath: configPath.path) else { return nil }
        // The file's own size: a link's is the length of the path it holds.
        let file = configPath.resolvingSymlinksInPath()
        let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        return ConfigBackup(
            id: "current:\(configPath.path)",
            path: configPath,
            timestamp: values?.contentModificationDate ?? .now,
            fileSize: Int64(values?.fileSize ?? 0)
        )
    }
}
