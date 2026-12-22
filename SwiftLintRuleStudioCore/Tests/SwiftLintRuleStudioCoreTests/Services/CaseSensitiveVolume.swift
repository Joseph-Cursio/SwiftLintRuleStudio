//
//  CaseSensitiveVolume.swift
//  SwiftLintRuleStudioCoreTests
//

import Foundation
import Testing

/// A disk image that tells file names apart by case, mounted in the user's caches: not in the temp folder,
/// as SwiftLint reads paths there two ways.
nonisolated struct CaseSensitiveVolume {
    let root: URL
    private let folder: URL

    init() throws {
        folder = URL.cachesDirectory
            .appending(path: "CaseSensitiveVolume-\(UUID().uuidString)", directoryHint: .isDirectory)
        root = folder.appending(path: "mounted", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let image = folder.appending(path: "image.dmg").path
        do {
            try Self.hdiutil(
                "create", "-size", "20m", "-fs", "Case-sensitive APFS", "-volname", "CaseSensitive", "-quiet", image
            )
            try Self.hdiutil("attach", image, "-mountpoint", root.path, "-nobrowse", "-quiet")
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    /// Ejects the image and deletes it.
    func remove() {
        do {
            try Self.hdiutil("detach", root.path, "-force", "-quiet")
            try FileManager.default.removeItem(at: folder)
        } catch {
            Issue.record("the disk image at \(folder.path) is still there: \(error)")
        }
    }

    private static func hdiutil(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "hdiutil \(arguments.joined(separator: " ")) failed")
    }
}
