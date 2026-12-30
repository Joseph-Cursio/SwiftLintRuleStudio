//
//  IsolatedUserDefaults.swift
//  SwiftLintRuleStudioTests
//

import Foundation

/// Provides isolated UserDefaults instances for each test to prevent cross-test contamination
public enum IsolatedUserDefaults {
    /// Where this process keeps the settings of its tests. It is deleted when the process ends, and not with each test,
    /// because SwiftUI can keep a screen that was tested, and with it the settings.
    nonisolated private static let folder: URL = {
        let created = FileManager.default.temporaryDirectory
            .appendingPathComponent("IsolatedUserDefaults-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: created, withIntermediateDirectories: true)
        } catch {
            fatalError("No folder for the tests' settings: \(error)")
        }
        atexit { try? FileManager.default.removeItem(at: Self.folder) }
        return created
    }()

    /// Creates a unique UserDefaults suite for the current test
    ///
    /// Its name is a path, and it is saved there. A suite with a plain name is saved in the developer's own
    /// `~/Library/Preferences`, and its file stays: `removePersistentDomain(forName:)` only empties it.
    public static func create(for testName: String) -> UserDefaults {
        // Use test name + UUID to ensure complete isolation
        let suiteName = folder.appendingPathComponent("\(testName).\(UUID().uuidString)").path
        guard let userDefaults = UserDefaults(suiteName: suiteName) else {
            fatalError("Failed to create UserDefaults suite: \(suiteName)")
        }
        return userDefaults
    }
}
