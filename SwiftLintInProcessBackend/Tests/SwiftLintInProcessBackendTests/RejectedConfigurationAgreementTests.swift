//
//  RejectedConfigurationAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  A simulation refuses just the chains of parent and child configs the linked SwiftLint drops.
//

import Foundation
import SwiftLintInProcessBackend
import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite(.serialized)
struct RejectedConfigurationAgreementTests {
    /// What a config names, by the config's path from the folder holding the workspace `ws`.
    private typealias References = [String: String]

    /// The configs that are there: the workspace's own, and one beside it.
    nonisolated private static let files = ["ws/.swiftlint.yml", "base.yml"]
    /// Two that aren't, in one folder.
    nonisolated private static let missing = ["ws/gone.yml", "ws/lost.yml"]

    /// Every way for the two configs to name themselves, each other, the missing ones, or nothing.
    nonisolated private static let everyPair: [References] = {
        func references(in file: String) -> [String] {
            let names = (files + missing).map { target in
                file.hasPrefix("ws/")
                    ? (target.hasPrefix("ws/") ? String(target.dropFirst(3)) : "../" + target)
                    : target
            }
            let parents = [""] + names.map { "parent_config: \($0)\n" }
            let children = [""] + names.map { "child_config: \($0)\n" }
            return parents.flatMap { parent in children.map { parent + $0 } }
        }
        return references(in: files[0]).flatMap { root in
            references(in: files[1]).map { [files[0]: root, files[1]: $0] }
        }
        .filter { pair in
            // The missing ones differ in name alone, so the second is of use only beside the first.
            let written = pair.values.joined()
            return written.contains("gone.yml") || !written.contains("lost.yml")
        }
    }()

    private func write(_ references: References, in base: URL) throws -> URL {
        let workspace = base.appending(path: "ws", directoryHint: .isDirectory)
        let sources = workspace.appending(path: "Sources", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        // The second isn't included, and counts only where a copy's configuration is dropped.
        for file in [sources.appending(path: "A.swift"), workspace.appending(path: "B.swift")] {
            try "struct Thing {}\n".write(to: file, atomically: true, encoding: .utf8)
        }
        for (path, content) in references {
            // SwiftLint's defaults include nothing, so what it includes tells whether it took the chain.
            let config = content + (path == Self.files[0] ? "included: [Sources]\n" : "")
            try config.write(to: base.appending(path: path), atomically: true, encoding: .utf8)
        }
        return workspace
    }

    @Test("a simulation is refused where SwiftLint drops the chain, and only there")
    func refusesWhatSwiftLintDrops() async throws {
        var dropped = 0
        for references in Self.everyPair {
            // Outside `/private`, where SwiftLint takes some of these on some runs only.
            let base = URL.cachesDirectory
                .appending(path: "RejectedAgreement-\(UUID().uuidString)", directoryHint: .isDirectory)
            defer { try? FileManager.default.removeItem(at: base) }
            let workspace = try write(references, in: base)
            let isDropped = try SwiftLintConfigurationProbe.rootSettings(in: workspace).included.isEmpty
            dropped += isDropped ? 1 : 0

            let batch = try await ImpactSimulator(swiftLintCLI: SwiftLintInProcessActor()).simulateRules(
                ruleIds: ["explicit_top_level_acl"],
                workspace: Workspace(path: workspace),
                baseConfigPath: nil,
                classification: RuleClassification(optInRuleIds: ["explicit_top_level_acl"])
            )

            let result = try #require(batch.results.first)
            if case .failed(let reason) = result.measurement {
                #expect(isDropped, "\(references): \(reason ?? "")")
                #expect(reason?.hasPrefix("SwiftLint rejects this workspace's configuration") == true)
            } else {
                #expect(!isDropped, "\(references)")
                #expect(result.violationCount == 1, "\(references)")
            }
        }
        #expect(dropped > 0 && dropped < Self.everyPair.count)
    }
}
