//
//  ViolationStorageProblem.swift
//  SwiftLintRuleStudio
//
//  Why the app keeps violations in memory instead of in its database.
//

import Foundation

/// What keeps the app from using its violations database. Violations are kept in memory then, so what the user marked
/// before doesn't show, and new marks are gone when the app quits.
public struct ViolationStorageProblem: Equatable, Sendable {
    public let databasePath: URL
    /// SQLite's message, or the app's own when there is no folder for the file.
    public let reason: String
    /// False when the app couldn't make the file, as without its folder.
    public let fileExists: Bool

    public init(databasePath: URL, reason: String, fileExists: Bool = true) {
        self.databasePath = databasePath
        self.reason = reason
        self.fileExists = fileExists
    }
}

extension ViolationStorageActor {
    /// The database at `databasePath`, or the app's own. Where it can't be used, one in memory and the reason: the
    /// app still opens then, and the file stays as it is, with the user's marks in it (issue #383).
    static func openingOrInMemory(
        databasePath: URL?
    ) -> (storage: ViolationStorageProtocol, problem: ViolationStorageProblem?) {
        do {
            return (try ViolationStorageActor(databasePath: databasePath), nil)
        } catch {
            do {
                let path = try resolveDatabasePath(databasePath: databasePath, useInMemory: false)
                let reason = (error as? ViolationStorageError)?.reason ?? error.localizedDescription
                let fileExists = FileManager.default.fileExists(atPath: path.path(percentEncoded: false))
                return (
                    try ViolationStorageActor(useInMemory: true),
                    ViolationStorageProblem(databasePath: path, reason: reason, fileExists: fileExists)
                )
            } catch {
                // No file is to blame for this one, and the app has nowhere to keep violations.
                fatalError("Failed to initialize violation storage: \(error)")
            }
        }
    }
}

private extension ViolationStorageError {
    var reason: String {
        switch self {
        case .databaseNotOpen: "Database is not open"
        case .databaseOpenFailed(let message), .sqlError(let message): message
        }
    }
}
