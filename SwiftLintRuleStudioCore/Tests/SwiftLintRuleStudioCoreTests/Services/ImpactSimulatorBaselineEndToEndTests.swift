//
//  ImpactSimulatorBaselineEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  SwiftLint keys a baseline's violations by each file's path as `included` spells it: through a link, or
//  in another case than on disk (#205). A simulation must leave out what the baseline covers all the same,
//  and nothing else. Each layout is linted by the real swiftlint binary where it is and in the simulation's
//  copy.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

nonisolated private let swiftLintPath = [
    "/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint",
].first { FileManager.default.fileExists(atPath: $0) }

// @MainActor for the reason ImpactSimulatorShadowEndToEndTests gives.
// Serialized, as each case runs SwiftLint three times, and other tests have time limits.
@MainActor
@Suite(.serialized, .enabled(if: swiftLintPath != nil))
struct ImpactSimulatorBaselineEndToEndTests {
    /// `<base>/top/ws`, whose config includes `Sources` and `entry`. That leads to one of the folders `top/Kit`,
    /// which `top/KitLink` links to, and `far`, which `near/FarLink` does.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let entry: String
        /// The folder that leads to; nil for `Sources`.
        let folder: String?
        var more = ""
        /// The entry in its place when the baseline was made, if another.
        var oldEntry: String?

        var testDescription: String { (entry + " " + more).trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    nonisolated static let excluding = "excluded: [None]\n"

    nonisolated static let layouts = [
        Layout(entry: "../Kit", folder: "top/Kit"),
        Layout(entry: "../Kit", folder: "top/Kit", more: excluding),
        // Through a link.
        Layout(entry: "../../near/FarLink/*", folder: "far"),
        Layout(entry: "../../near/FarLink/*", folder: "far", more: excluding),
        Layout(entry: "<base>/near/FarLink/*", folder: "far"),
        Layout(entry: "../KitLink", folder: "top/Kit"),
        Layout(entry: "../KitLink/*.swift", folder: "top/Kit"),
        // In another case than on disk.
        Layout(entry: "../kit", folder: "top/Kit"),
        Layout(entry: "../KIT", folder: "top/Kit"),
        Layout(entry: "../KIT/*", folder: "top/Kit", more: excluding),
        Layout(entry: "<base>/TOP/KIT", folder: "top/Kit"),
        Layout(entry: "../../TOP/ws/Sources", folder: nil),
        // By way of the top of the disk, which the simulation's copy then stands for.
        Layout(entry: "<climb><base>/top/KIT", folder: "top/Kit"),
    ]

    /// Those whose baseline names the same files by another path, which SwiftLint takes for others.
    nonisolated static let respelledLayouts = [
        Layout(entry: "../KitLink/Sub", folder: "top/Kit/Sub", oldEntry: "../Kit/Sub"),
        Layout(entry: "../Kit/Sub", folder: "top/Kit/Sub", oldEntry: "../KitLink/Sub"),
        Layout(entry: "../KIT/Sub", folder: "top/Kit/Sub", oldEntry: "../Kit/Sub"),
    ]

    @Test("a baseline covers the files `included` names through a link or in another case", arguments: layouts)
    func baselineCoversFilesAsSpelled(layout: Layout) async throws {
        try await check(layout, in: .cachesDirectory, isCovered: true)
    }

    @Test("so too under /private", arguments: layouts)
    func baselineUnderPrivate(layout: Layout) async throws {
        // Excluding something there, SwiftLint 0.65.1 takes its own keys for files in the workspace for others.
        try await check(layout, in: FileManager.default.temporaryDirectory, isCovered: layout.more.isEmpty)
    }

    @Test("a baseline doesn't cover files that `included` has since come to name by another path",
          arguments: respelledLayouts)
    func baselineOfAnotherPath(layout: Layout) async throws {
        try await check(layout, in: .cachesDirectory, isCovered: true)
        try await check(layout, in: FileManager.default.temporaryDirectory, isCovered: true)
    }

    @Test("nor under /private, where SwiftLint spells a file it lists in a folder another way than one named")
    func baselineOfNamedFile() async throws {
        let layout = Layout(entry: "../Kit/Sub", folder: "top/Kit/Sub", oldEntry: "../Kit/Sub/Old.swift")
        try await check(layout, in: FileManager.default.temporaryDirectory, isCovered: true)
    }

    /// Makes `layout` in a new folder in `holder`, with a baseline of the violations in it, and a file with one
    /// more in each folder. Those are what SwiftLint reports there, when the baseline `isCovered` by the rest,
    /// and the simulation too.
    private func check(_ layout: Layout, in holder: URL, isCovered: Bool) async throws {
        let base = holder.appending(path: "BaselineTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appending(path: "top/ws", directoryHint: .isDirectory)
        for folder in ["top/ws/Sources", "top/Kit", "top/Kit/Sub", "far"] {
            try write("let a = 1\n", to: base.appending(path: "\(folder)/Old.swift"))
        }
        for (link, destination) in [("top/KitLink", "Kit"), ("near/FarLink", "../far")] {
            let path = base.appending(path: link)
            let folder = path.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(atPath: path.path, withDestinationPath: destination)
        }
        let climb = workspace.pathComponents.dropFirst().map { _ in ".." }.joined(separator: "/")
        func text(_ entry: String) -> String {
            let path = entry.replacingOccurrences(of: "<climb>", with: climb)
                .replacingOccurrences(of: "<base>", with: base.path)
            return "included:\n  - Sources\n  - \"\(path)\"\n" + layout.more
        }
        let config = workspace.appending(path: ".swiftlint.yml")
        try write(text(layout.oldEntry ?? layout.entry), to: config)
        try await writeBaseline(in: workspace)
        try write(text(layout.entry) + "baseline: baseline.json\n", to: config)
        let folders = ["top/ws/Sources", layout.folder].compactMap(\.self)
        for folder in folders {
            try write("let a = 1\n", to: base.appending(path: "\(folder)/New.swift"))
        }
        let cache = CacheManager(cacheDirectory: base.appending(path: "cache", directoryHint: .isDirectory))
        let cli = SwiftLintCLIActor(cacheManager: cache)

        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = reported.filter { $0["rule_id"] as? String == "identifier_name" }
            .compactMap { $0["file"] as? String }
        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "identifier_name",
            workspace: Workspace(path: workspace),
            baseConfigPath: config,
            options: RuleSimulationOptions(isOptIn: false)
        )

        let uncovered = layout.oldEntry == nil ? [] : [layout.folder].compactMap { $0.map { $0 + "/Old.swift" } }
        let expected = (folders.map { $0 + "/New.swift" } + uncovered).sorted()
        let real = onDisk(files, workspace: workspace, base: base)
        if isCovered { #expect(real == expected) }
        #expect(real.count { $0.hasSuffix("New.swift") } == folders.count)
        #expect(result.isMeasured)
        #expect(onDisk(Array(result.affectedFiles), workspace: workspace, base: base) == real)
    }

    /// SwiftLint's own baseline of `workspace`, at `baseline.json`.
    private func writeBaseline(in workspace: URL) async throws {
        let make = Process()
        make.executableURL = try URL(fileURLWithPath: #require(swiftLintPath))
        make.arguments = ["lint", "--quiet", "--no-cache", "--write-baseline", "baseline.json"]
        make.currentDirectoryURL = workspace
        make.standardOutput = FileHandle.nullDevice
        make.standardError = FileHandle.nullDevice
        // Not `waitUntilExit()`, which would hold up every other test on the main actor.
        try await withCheckedThrowingContinuation { (exited: CheckedContinuation<Void, any Error>) in
            make.terminationHandler = { _ in exited.resume() }
            do {
                try make.run()
            } catch {
                make.terminationHandler = nil
                exited.resume(throwing: error)
            }
        }
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    /// `files`, each relative to the workspace or absolute, by their real paths from `base`, once each.
    private func onDisk(_ files: [String], workspace: URL, base: URL) -> [String] {
        let paths = files.compactMap { file in
            realpath(file.hasPrefix("/") ? file : workspace.path + "/" + file, nil).map { real in
                defer { free(real) }
                return String(cString: real)
            }
        }
        let above = realpath(base.path, nil).map { real in
            defer { free(real) }
            return String(cString: real) + "/"
        } ?? ""
        return Set(paths.map { String($0.dropFirst(above.count)) }).sorted()
    }
}
