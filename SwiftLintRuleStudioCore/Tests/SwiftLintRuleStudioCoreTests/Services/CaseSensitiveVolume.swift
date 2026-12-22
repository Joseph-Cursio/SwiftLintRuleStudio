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

    /// Runs `body` with a new image mounted, then ejects it and deletes it.
    @MainActor
    static func with(_ body: (Self) async throws -> Void) async throws {
        let volume = try await Self()
        do {
            try await body(volume)
        } catch {
            await volume.remove()
            throw error
        }
        await volume.remove()
    }

    private init() async throws {
        folder = URL.cachesDirectory
            .appending(path: "CaseSensitiveVolume-\(UUID().uuidString)", directoryHint: .isDirectory)
        root = folder.appending(path: "mounted", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let image = folder.appending(path: "image.dmg").path
        do {
            try await Self.hdiutil(
                "create", "-size", "20m", "-fs", "Case-sensitive APFS", "-volname", "CaseSensitive", "-quiet", image
            )
            try await Self.hdiutil("attach", image, "-mountpoint", root.path, "-nobrowse", "-quiet")
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    private func remove() async {
        do {
            try await Self.hdiutil("detach", root.path, "-force", "-quiet")
            try FileManager.default.removeItem(at: folder)
        } catch {
            Issue.record("the disk image at \(folder.path) is still there: \(error)")
        }
    }

    /// Waits without holding up a thread, as other tests time what they do.
    private static func hdiutil(_ arguments: String...) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        try #require(status == 0, "hdiutil \(arguments.joined(separator: " ")) failed")
    }
}
