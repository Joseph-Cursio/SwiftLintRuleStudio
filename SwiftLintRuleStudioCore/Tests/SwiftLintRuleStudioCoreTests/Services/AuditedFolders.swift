//
//  AuditedFolders.swift
//  SwiftLintRuleStudioCoreTests
//
//  Folders for a test that lints a workspace with the real swiftlint binary, and audits it.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore

/// A folder that holds a workspace, `ws`, and one outside it, `<far>`.
@MainActor
struct AuditedFolders {
    let base: URL
    let far: URL
    let cli: SwiftLintCLIActor
    private let cacheFolder: URL
    var workspace: URL { base.appending(path: "ws", directoryHint: .isDirectory) }

    init(_ places: ImpactSimulatorTwoRoutesEndToEndTests.Places) throws {
        let name = "AuditPathsTests-\(UUID().uuidString)"
        base = places.workspace.resolvingSymlinksInPath().appending(path: name, directoryHint: .isDirectory)
        far = places.folder.appending(path: name + "-far", directoryHint: .isDirectory)
        cacheFolder = URL.cachesDirectory.appending(path: name + "-cache", directoryHint: .isDirectory)
        cli = SwiftLintCLIActor(cacheManager: CacheManager(cacheDirectory: cacheFolder))
    }

    func remove() {
        for folder in [base, far, cacheFolder] { try? FileManager.default.removeItem(at: folder) }
    }

    private func filled(_ text: String) -> String {
        // A baseline has a path without the slash it starts with.
        text.replacingOccurrences(of: "\"<far>", with: "\"" + far.path.dropFirst())
            .replacingOccurrences(of: "<far>", with: far.path)
            .replacingOccurrences(of: "<base>", with: base.path)
    }

    private func path(_ place: String) -> String { place.hasPrefix("<") ? filled(place) : base.path + "/" + place }

    func write(_ files: [String: String?]) throws {
        for case let (place, content?) in files {
            let url = URL(fileURLWithPath: path(place))
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try filled(content).write(to: url, atomically: true, encoding: .utf8)
        }
    }

    func link(_ place: String, to target: String) throws {
        try FileManager.default.createSymbolicLink(atPath: path(place), withDestinationPath: filled(target))
    }

    func names(_ files: [String]) -> [String] {
        files.map { URL(fileURLWithPath: $0).lastPathComponent }.sorted()
    }

    /// The files with violations, one for each.
    @discardableResult
    func simulate(_ rule: String, options: [String: AnyCodable]? = nil, openAt place: String = "ws") async throws
        -> [String] {
        let opened = base.appending(path: place, directoryHint: .isDirectory)
        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: rule,
            workspace: Workspace(path: opened),
            baseConfigPath: opened.appending(path: ".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: rule == "file_name", parameterOverrides: options)
        )
        return names(result.violations.map(\.filePath))
    }
}
