import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// Version History: the backups the app has of the project's .swiftlint.yml, and what the user does with them.
extension RuleStudioWorld {
    /// The app's own backups, in a folder of the scenario's.
    var backups: ConfigBackupStore {
        ConfigBackupStore(root: files.backups)
    }

    private var history: ConfigVersionHistoryService {
        let trashWorks = trashWorks
        return ConfigVersionHistoryService(now: .fixed(now), backups: backups) { file in
            guard trashWorks else {
                throw CocoaError(.fileWriteNoPermission)
            }
            try FileManager.default.removeItem(at: file)
        }
    }

    /// Every backup Version History lists, in its order, each with its file's text.
    func listedBackups() throws -> [(taken: String, text: String)] {
        _ = try requireConfig()
        return try history.listBackups(for: files.config).map { backup in
            let text = try history.loadBackup(backup)
            return (AppClock.text(backup.timestamp), text.trimmingCharacters(in: .newlines))
        }
    }

    /// How many backups Version History says are in the project folder.
    func backupsInProject() throws -> Int {
        _ = try requireConfig()
        return history.legacyBackupCount(for: files.config)
    }

    /// `Given the project folder has these backups:`. What an earlier version of the app left there.
    func leaveBackup(of text: String, taken: String) throws {
        let seconds = try Int(AppClock.time(taken).timeIntervalSince1970)
        try files.write(text + "\n", to: ".swiftlint.yml.\(seconds).backup")
    }

    /// `When the user restores the backup from …`. A preview that shows something other than what is restored fails
    /// the step.
    func restoreBackup(from taken: String) throws {
        _ = try requireConfig()
        let listed = history.listBackups(for: files.config)
        guard let backup = listed.first(where: { AppClock.text($0.timestamp) == taken }) else {
            throw StepFailure("Version History has no backup from \(taken).")
        }
        let preview = try history.diffRestoring(backup, over: files.config)
        try history.restoreBackup(backup, to: files.config)
        try requireSaved(as: preview)
        try readBack(after: .configurationDidRestore)
    }

    /// `When the user keeps only the last … backups`.
    func prune(keeping count: Int) throws {
        _ = try requireConfig()
        try history.pruneOldBackups(for: files.config, keepCount: count)
    }

    /// `When the user moves the backups out of the project`. The app offers it only while there are some.
    func moveBackupsOutOfProject() throws {
        guard try backupsInProject() > 0 else {
            throw StepFailure("The project folder has no backups, so the app doesn't offer to move any.")
        }
        _ = try history.moveLegacyBackups(for: files.config)
    }
}
