//
//  ConfigurationLinkTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Which file a save changes when the configuration is a symlink, as the app says before it saves.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct ConfigurationLinkTests {
    /// A folder with `shared.yml` and a project folder, whose config is a link to `target` if one is given.
    private func makeProject(linkedTo target: String?) throws -> (folder: URL, config: URL) {
        let folder = TestTempDirectory.make("configlink")
        let project = folder.appendingPathComponent("project")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        try "strict: true\n".write(to: folder.appendingPathComponent("shared.yml"), atomically: true, encoding: .utf8)
        let config = project.appendingPathComponent(".swiftlint.yml")
        if let target {
            try FileManager.default.createSymbolicLink(atPath: config.path, withDestinationPath: target)
        } else {
            try "strict: false\n".write(to: config, atomically: true, encoding: .utf8)
        }
        return (folder, config)
    }

    @Test("a save changes the file at the end of the links", arguments: ["../shared.yml", "../middle.yml"])
    func leadsToFile(target: String) throws {
        let (folder, config) = try makeProject(linkedTo: target)
        try FileManager.default.createSymbolicLink(
            atPath: folder.appendingPathComponent("middle.yml").path,
            withDestinationPath: "shared.yml"
        )
        let file = try #require(ConfigurationLink.destination(of: config))
        #expect(file.lastPathComponent == "shared.yml")

        try YAMLConfigurationEngine.save(YAMLConfigurationEngine.YAMLConfig(), to: config, createBackup: false)
        #expect(try String(contentsOf: file, encoding: .utf8) != "strict: true\n")
    }

    @Test("a missing file is made at the end of the link, by the default configuration too")
    @MainActor
    func leadsToMissingFile() throws {
        let (folder, config) = try makeProject(linkedTo: "../missing.yml")
        let file = try #require(ConfigurationLink.destination(of: config))
        #expect(file.lastPathComponent == "missing.yml")

        let project = config.deletingLastPathComponent()
        try "let a = 1\n".write(to: project.appendingPathComponent("A.swift"), atomically: true, encoding: .utf8)
        let manager = WorkspaceManager.createForTesting(testName: #function)
        try manager.openWorkspace(at: project)
        try manager.createDefaultConfigFile()
        let made = folder.appendingPathComponent("missing.yml")
        #expect(try String(contentsOf: made, encoding: .utf8).contains("reporter:"))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: config.path) == "../missing.yml")
    }

    @Test("no other file changes when the config is a plain file, or a link to itself", arguments: [
        nil, ".swiftlint.yml",
    ])
    func leadsNowhere(target: String?) throws {
        let (_, config) = try makeProject(linkedTo: target)
        #expect(ConfigurationLink.destination(of: config) == nil)
    }

    @Test("a config of its own, in a project opened through a link to its folder, isn't shared")
    func linkedFolder() throws {
        let (folder, _) = try makeProject(linkedTo: nil)
        let link = folder.appendingPathComponent("opened")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "project")
        #expect(ConfigurationLink.destination(of: link.appendingPathComponent(".swiftlint.yml")) == nil)
    }
}
