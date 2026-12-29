//
//  FileIOLiveTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The real file system, as a restore uses it. `copy` takes the safety backup first: it must
//  never overwrite a backup, and must make the store folder a restore may be the first to need.
//  `write` then puts the version back: through a symlink, as a save does.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct FileIOLiveTests {

    @Test("copy creates the destination's folder and never overwrites")
    func copyCreatesFoldersAndNeverOverwrites() throws {
        let directory = TestTempDirectory.make("fileio")
        let source = directory.appendingPathComponent("source.yml")
        try "new\n".write(to: source, atomically: true, encoding: .utf8)

        let fresh = directory.appendingPathComponent("a/b/copy.yml")
        try FileIO.live.copy(source, fresh)
        #expect(try String(contentsOf: fresh, encoding: .utf8) == "new\n")

        let existing = directory.appendingPathComponent("existing.yml")
        try "kept\n".write(to: existing, atomically: true, encoding: .utf8)
        #expect(throws: (any Error).self) { try FileIO.live.copy(source, existing) }
        #expect(try String(contentsOf: existing, encoding: .utf8) == "kept\n")
    }

    @Test("a restore of a symlinked config writes to the file the link leads to, and keeps the link")
    func restoreKeepsLink() throws {
        let directory = TestTempDirectory.make("fileio")
        let shared = directory.appendingPathComponent("shared.yml")
        try "strict: true\n".write(to: shared, atomically: true, encoding: .utf8)
        let config = directory.appendingPathComponent(".swiftlint.yml")
        try FileManager.default.createSymbolicLink(atPath: config.path, withDestinationPath: "shared.yml")
        let store = ConfigBackupStore(root: directory.appendingPathComponent("backups"))
        try store.backUp(config, at: Date(timeIntervalSince1970: 1_700_000_000))
        try "strict: false\n".write(to: shared, atomically: true, encoding: .utf8)

        let history = ConfigVersionHistoryService(backups: store)
        let version = try #require(history.listBackups(for: config).first)
        try history.restoreBackup(version, to: config)

        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: config.path) == "shared.yml")
        #expect(try String(contentsOf: shared, encoding: .utf8) == "strict: true\n")
        // What the shared file held before can be brought back too.
        let newest = try #require(history.listBackups(for: config).first)
        #expect(try history.loadBackup(newest) == "strict: false\n")
    }
}
