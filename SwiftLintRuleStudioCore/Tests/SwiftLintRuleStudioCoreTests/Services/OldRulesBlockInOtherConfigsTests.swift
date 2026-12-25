//
//  OldRulesBlockInOtherConfigsTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The `rules` block of older versions of the app, in a config the app doesn't save: one the workspace's own pulls in,
//  or a folder's. SwiftLint doesn't know the block, so there it says nothing (#341).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
final class OldRulesBlockInOtherConfigsTests {
    private let workspace: URL

    init() {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("OldRulesBlock-\(UUID().uuidString)", isDirectory: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: workspace)
    }

    @discardableResult
    private func write(_ text: String, to path: String) throws -> URL {
        let file = workspace.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// The workspace's own config, with `link` to a file that holds `text`.
    private func config(pullingInBy link: String, _ text: String) throws -> YAMLConfig {
        let address = "https://example.com/base.yml"
        let isRemote = link.hasSuffix(address)
        let file = try write(isRemote ? "\(link)\n" : "\(link): other.yml\n", to: ".swiftlint.yml")
        if isRemote {
            let cached = ConfigTreeDiscovery.remoteConfigCacheURL(for: address, in: workspace)
            try write(text, to: String(cached.path.dropFirst(workspace.path.count + 1)))
        } else {
            try write(text, to: "other.yml")
        }
        return try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
    }

    @Test(
        "the block in a config the file pulls in changes nothing",
        arguments: ["parent_config", "child_config", "parent_config: https://example.com/base.yml"],
        ["only_rules: [line_length]\n", "disabled_rules: [line_length]\n", "line_length: 90\n"]
    )
    func ignoresBlockInLinkedConfigs(link: String, rest: String) throws {
        let without = try config(pullingInBy: link, rest)
        let block = "rules:\n  todo: false\n  line_length: {warning: 200}\n  empty_count: {enabled: false}\n"
        let with = try config(pullingInBy: link, block + rest)

        #expect(with == without)
        #expect(with.settingsInEffect(of: "line_length") == without.settingsInEffect(of: "line_length"))
        // It is read at all.
        #expect(try without != config(pullingInBy: link, "force_cast: error\n"))
    }

    @Test("a rule the block turns off beside only_rules can be turned on")
    func turnsOnRule() throws {
        var config = try config(pullingInBy: "parent_config", "rules:\n  todo: false\nonly_rules: [line_length]\n")
        config.turnOnRule("todo", kind: .standard)

        #expect(config.optInRules == ["todo"])
    }

    @Test("the block in a folder's config turns nothing off there, but in the root config it still does")
    func readsBlockInRootConfigOnly() throws {
        try write("rules:\n  force_cast: false\n", to: ".swiftlint.yml")
        try write("rules:\n  todo: false\n", to: "Sources/.swiftlint.yml")
        let tree = ConfigTreeDiscovery().discover(in: workspace)

        #expect(tree.rootConfig?.config?.disabledRules == ["force_cast"])
        let nested = try #require(tree.nestedConfigs.first?.config)
        #expect(nested.disabledRules == nil)
        #expect(nested.rules.isEmpty)
    }
}
