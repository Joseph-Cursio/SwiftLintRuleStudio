//
//  SimulationWorkspaceEnableTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What the mirror's configs say once a rule is enabled: the rule on in the root configuration,
//  under its deprecated names too, nested configs as Enable leaves them, nothing that writes
//  outside the mirror, and nothing SwiftLint can't read.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct SimulationWorkspaceEnableTests {

    // MARK: - Helpers

    private func makeTempFolder() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShadowEnableTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    private func makeShadow(for workspace: URL, applying ruleId: String) throws -> SimulationWorkspace {
        let shadow = try SimulationWorkspaceBuilder()
            .makeWorkspace(for: Workspace(path: workspace), baseConfigPath: nil)
        try shadow.applyRule(ruleId, isOptIn: false, isAnalyzer: false, parameterOverrides: nil)
        return shadow
    }

    private func text(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    // MARK: - Deprecated names

    @Test("enabling a rule takes its deprecated names out of disabled_rules, and leaves other rules alone")
    func deprecatedNamesAreRemoved() {
        var config = YAMLConfigurationEngine.YAMLConfig()
        config.disabledRules = ["variable_name", "todo"]
        config.onlyRules = ["variable_name", "line_length"]

        ConfigRuleEnabler.enableRule("identifier_name", in: &config, isOptIn: false, isAnalyzer: false)

        #expect(config.disabledRules == ["todo"])
        // only_rules already names the rule by its alias, which SwiftLint reads as the rule.
        #expect(config.onlyRules == ["variable_name", "line_length"])
        let identifierName = Rule(id: "identifier_name", name: "", description: "", category: .style, isOptIn: false)
        #expect(RuleEnablementResolver.isRuleEnabled(identifierName, config: config))
    }

    @Test("a simulation with other options keeps the severity a parent config gives the rule, or keeps out what it has")
    func optionsBesideParentConfig() throws {
        let workspace = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let config = workspace.appendingPathComponent(".swiftlint.yml")
        try write("todo: error\nnesting:\n  type_level: 4\n", to: workspace.appendingPathComponent("team.yml"))
        try write("parent_config: team.yml\nnesting:\n  ignore_coding_keys: false\n", to: config)

        var changed = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: config)
        for (ruleId, options) in [("todo", ["only": AnyCodable(["FIXME"])]), ("nesting", [:])] {
            ConfigRuleEnabler.enableRule(
                ruleId, in: &changed, isOptIn: false, isAnalyzer: false, parameterOverrides: options
            )
        }
        #expect(changed.settings(of: "todo")?.severity == .error)
        #expect(try YAMLConfigurationEngine.serialize(changed).contains("nesting: {}\n"))
    }

    @Test("the rule is enabled in the configs the root pulls in, not in nested ones")
    func rootConfigurationOnly() throws {
        let base = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appendingPathComponent("ws")
        try write("disabled_rules:\n  - force_cast\n", to: base.appendingPathComponent("base.yml"))
        try write("parent_config: ../base.yml\n", to: workspace.appendingPathComponent(".swiftlint.yml"))
        try write("disabled_rules:\n  - force_cast\n", to: workspace.appendingPathComponent("Legacy/.swiftlint.yml"))
        try write("let a = 1\n", to: workspace.appendingPathComponent("Legacy/A.swift"))

        let shadow = try makeShadow(for: workspace, applying: "force_cast")
        defer { shadow.cleanup() }

        let parent = shadow.root.deletingLastPathComponent().appendingPathComponent("base.yml")
        #expect(try YAMLConfigurationEngine.loadConfig(at: parent).disabledRules?.contains("force_cast") != true)
        let nested = shadow.root.appendingPathComponent("Legacy/.swiftlint.yml")
        #expect(try YAMLConfigurationEngine.loadConfig(at: nested).disabledRules == ["force_cast"])
    }

    // MARK: - Custom rules

    @Test("custom_rules counts under the name of every custom rule the configs define")
    func customRuleNames() throws {
        let workspace = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: workspace) }
        try write(
            "custom_rules:\n  no_number:\n    regex: NSNumber\n",
            to: workspace.appendingPathComponent(".swiftlint.yml")
        )
        try write(
            "custom_rules:\n  no_print:\n    regex: print\n",
            to: workspace.appendingPathComponent("Sub/.swiftlint.yml")
        )
        try write("let a = 1\n", to: workspace.appendingPathComponent("Sub/A.swift"))

        let shadow = try makeShadow(for: workspace, applying: "custom_rules")
        defer { shadow.cleanup() }

        #expect(shadow.reportedRuleIds(for: "custom_rules") == ["custom_rules", "no_number", "no_print"])
        #expect(shadow.reportedRuleIds(for: "force_cast") == ["force_cast"])
    }

    // MARK: - Baselines

    @Test("write_baseline is dropped from every config, and baseline points at the user's file")
    func baselineKeys() throws {
        let workspace = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: workspace) }
        try write(
            "baseline: baseline.json\nwrite_baseline: /tmp/team-baseline.json\n",
            to: workspace.appendingPathComponent(".swiftlint.yml")
        )
        try write("write_baseline: nested.json\n", to: workspace.appendingPathComponent("Sub/.swiftlint.yml"))
        try write("let a = 1\n", to: workspace.appendingPathComponent("Sub/A.swift"))

        let shadow = try makeShadow(for: workspace, applying: "force_cast")
        defer { shadow.cleanup() }

        let root = try text(shadow.root.appendingPathComponent(".swiftlint.yml"))
        #expect(!root.contains("write_baseline"))
        #expect(root.contains(workspace.appendingPathComponent("baseline.json").standardizedFileURL.path))
        #expect(try !text(shadow.root.appendingPathComponent("Sub/.swiftlint.yml")).contains("write_baseline"))
    }

    @Test("a baseline key naming a file by its whole path moves to the mirror, under each spelling there")
    func baselineKeysMove() {
        let places = [
            MirrorBaseline.Place(real: "/Users/me/App", mirror: nil),
            MirrorBaseline.Place(real: "/Users/me/Shared", mirror: "/var/folders/xy/T/m/Shared"),
        ]

        #expect(MirrorBaseline.move("Sources/A.swift", to: places) == nil, "relative: right as it is")
        #expect(MirrorBaseline.move("Users/me/App/Sources/A.swift", to: places) == ["Sources/A.swift"])
        let moved = MirrorBaseline.move("Users/me/Shared/S.swift", to: places) ?? []
        #expect(moved.contains("var/folders/xy/T/m/Shared/S.swift"))
        #expect(moved.contains("private/var/folders/xy/T/m/Shared/S.swift"))
        #expect(MirrorBaseline.move("Users/me/Other/O.swift", to: places) == nil)
    }

    @Test("a baseline's key in a folder inside another is moved to every copy that may hold it, whatever the order")
    func baselineKeysInNestedFolders() {
        let places = [
            MirrorBaseline.Place(real: "/Users/me", mirror: "/m/outside/0/tree"),
            MirrorBaseline.Place(real: "/Users/me/top", mirror: "/m"),
            // A file `included` names is at its own place, and one a link leads to may be apart from it.
            MirrorBaseline.Place(real: "/Users/me/top", mirror: "/m/outside/1/tree"),
            MirrorBaseline.Place(real: "/Users/me/top/ws", mirror: nil),
        ]
        for ordered in [places, places.reversed()] {
            #expect(MirrorBaseline.move("Users/me/top/ws/Sources/A.swift", to: ordered) == ["Sources/A.swift"])
            let inner = MirrorBaseline.move("Users/me/top/P.swift", to: ordered) ?? []
            #expect(inner.contains("m/P.swift"))
            #expect(inner.contains("m/outside/1/tree/P.swift"))
            #expect(inner.contains("m/outside/0/tree/top/P.swift"))
            #expect(Set(inner).count == inner.count)
            #expect(MirrorBaseline.move("Users/me/F.swift", to: ordered)?.contains("m/outside/0/tree/F.swift") == true)
        }
    }

    @Test("a baseline's key in no copied folder is moved below the container, spelled as it is (#205)")
    func baselineKeysAsSpelled() {
        let places = [
            MirrorBaseline.Place(real: "/Users/me/Kit", mirror: "/m/Kit"),
            MirrorBaseline.Place(real: "/Users/me", mirror: "/m"),
            MirrorBaseline.Place(real: "/Users/me/App", mirror: nil),
        ]

        // `KIT` is another folder than `Kit` where the disk minds case, so not moved to that one's copy.
        for file in ["near/Link/F.swift", "KIT/K.swift", "Kit/K.swift"] {
            let moved = MirrorBaseline.move("Users/me/\(file)", to: places)
            #expect(moved == ["Users/me/\(file)", "m/\(file)"])
        }
        #expect(MirrorBaseline.move("Users/you/Y.swift", to: places) == nil)
        #expect(MirrorBaseline.move("Users/me/App/Sources/A.swift", to: places) == ["Sources/A.swift"])
    }

    @Test("the copy of a baseline names a file `included` reaches through a link where the mirror has it (#205)")
    func baselineCopyThroughLink() throws {
        let base = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appendingPathComponent("top/ws")
        try write("let a = 1\n", to: workspace.appendingPathComponent("Sources/A.swift"))
        try write("let a = 1\n", to: base.appendingPathComponent("far/F.swift"))
        let near = base.appendingPathComponent("near")
        try FileManager.default.createDirectory(at: near, withIntermediateDirectories: true)
        let link = near.appendingPathComponent("Link").path
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "../far")
        try write(
            "included: [Sources, \"../../near/Link/*\"]\nbaseline: baseline.json\n",
            to: workspace.appendingPathComponent(".swiftlint.yml")
        )
        let entries = ["Sources/A.swift", String(link.dropFirst()) + "/F.swift"].map { file in
            ["text": "", "violation": ["location": ["file": file]]] as [String: Any]
        }
        let baseline = try JSONSerialization.data(withJSONObject: entries)
        try baseline.write(to: workspace.appendingPathComponent("baseline.json"))

        let shadow = try makeShadow(for: workspace, applying: "identifier_name")
        defer { shadow.cleanup() }

        let copy = try Data(contentsOf: shadow.root.appendingPathComponent(MirrorBaseline.copyName(index: 0)))
        let copied = try #require(try JSONSerialization.jsonObject(with: copy) as? [[String: Any]])
        let files = copied.compactMap { ($0["violation"] as? [String: [String: String]])?["location"]?["file"] }
        #expect(files.contains("Sources/A.swift"))
        let mirrored = shadow.root.deletingLastPathComponent().deletingLastPathComponent().path + "/near/Link/F.swift"
        #expect(FileManager.default.fileExists(atPath: mirrored))
        #expect(files.contains(String(MirrorPaths.unprivate(mirrored).dropFirst())))
    }

    @Test("a baseline's key keeps or lacks the /private macOS hides, where its file's copy can too")
    func baselineKeysUnderPrivate() {
        let places = [
            MirrorBaseline.Place(real: "/tmp/top/Kit", mirror: "/private/var/m/Kit"),
            MirrorBaseline.Place(real: "/tmp/far", mirror: "/Users/me/far"),
        ]

        #expect(MirrorBaseline.move("tmp/top/Kit/K.swift", to: places) == ["tmp/top/Kit/K.swift", "var/m/Kit/K.swift"])
        #expect(MirrorBaseline.move("private/tmp/top/Kit/K.swift", to: places)
            == ["private/tmp/top/Kit/K.swift", "private/var/m/Kit/K.swift"])
        #expect(MirrorBaseline.move("private/tmp/far/F.swift", to: places)
            == ["private/tmp/far/F.swift", "Users/me/far/F.swift"])
    }

    @Test("a container standing for the whole disk takes every whole path, and leaves a relative one too")
    func baselineKeysBelowTheTop() {
        let places = [MirrorBaseline.Place(real: "/", mirror: "/m")]

        #expect(MirrorBaseline.move("opt/kit/K.swift", to: places)?.contains("m/opt/kit/K.swift") == true)
        #expect(MirrorBaseline.move("private/tmp/K.swift", to: places)?.contains("m/tmp/K.swift") == true)
        let relative = MirrorBaseline.move("Sources/A.swift", to: places)
        #expect(relative?.contains("Sources/A.swift") == true, "it may be the workspace's")
    }

    // MARK: - Lists SwiftLint doesn't read

    @Test("an included list holding a number is left out of the mirror, as SwiftLint leaves it unread")
    func nonStringListIsDropped() throws {
        let workspace = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: workspace) }
        try write(
            "included:\n  - Sources\n  - 2024\nexcluded: Pods\n",
            to: workspace.appendingPathComponent(".swiftlint.yml")
        )
        try write("let a = 1\n", to: workspace.appendingPathComponent("Sources/A.swift"))

        let shadow = try makeShadow(for: workspace, applying: "force_cast")
        defer { shadow.cleanup() }

        let config = try YAMLConfigurationEngine.loadConfig(at: shadow.root.appendingPathComponent(".swiftlint.yml"))
        #expect(config.included == nil)
        #expect(config.excluded == ["Pods"])
    }

    // MARK: - Reading back

    @Test("a config SwiftLint can't read back is refused with the path it was written for")
    func unreadableWrite() throws {
        let folder = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bad = folder.appendingPathComponent("bad.yml")
        try write("number_separator:\n  exclude_ranges:\n    - max: 2030\n    min: 1900\n", to: bad)
        let list = folder.appendingPathComponent("list.yml")
        try write("- a\n- b\n", to: list)
        let empty = folder.appendingPathComponent("empty.yml")
        try write("", to: empty)

        let error = #expect(throws: MirrorConfigWriteError.self) {
            try MirrorConfigWriteError.checkReadable(bad, writtenFor: "Sub/.swiftlint.yml")
        }
        #expect(error?.localizedDescription.contains("Sub/.swiftlint.yml") == true)
        #expect(throws: MirrorConfigWriteError.self) {
            try MirrorConfigWriteError.checkReadable(list, writtenFor: ".swiftlint.yml")
        }
        #expect(throws: Never.self) {
            try MirrorConfigWriteError.checkReadable(empty, writtenFor: ".swiftlint.yml")
        }
    }

    @Test("a config with exclude_ranges is written readably, with the ranges intact")
    func excludeRangesConfig() throws {
        // The engine once misaligned a list of mappings like this one, which SwiftLint can't read.
        let workspace = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: workspace) }
        try write(
            "number_separator:\n  minimum_length: 3\n  exclude_ranges:\n    - min: 1900\n      max: 2030\n",
            to: workspace.appendingPathComponent(".swiftlint.yml")
        )
        try write("let a = 1\n", to: workspace.appendingPathComponent("Sources/A.swift"))
        let shadow = try SimulationWorkspaceBuilder()
            .makeWorkspace(for: Workspace(path: workspace), baseConfigPath: nil)
        defer { shadow.cleanup() }

        try shadow.applyRule("force_cast", isOptIn: false, isAnalyzer: false, parameterOverrides: nil)

        let written = try text(shadow.root.appendingPathComponent(".swiftlint.yml"))
        #expect(written.contains("1900"))
        #expect(written.contains("2030"))
    }
}
