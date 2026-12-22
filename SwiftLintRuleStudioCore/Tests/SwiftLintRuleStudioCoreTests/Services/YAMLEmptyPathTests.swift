//
//  YAMLEmptyPathTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  An empty path in `included` or `excluded`, which SwiftLint takes for the config's own folder. The app
//  used to refuse every save of such a file (#213).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct YAMLEmptyPathTests {
    private typealias Engine = YAMLConfigurationEngine

    /// `text` in a `.swiftlint.yml` of its own, for `body` to change, and what the file holds after.
    private func changed(_ text: String, by body: (URL) throws -> Void) throws -> String {
        let folder = FileManager.default.temporaryDirectory.appending(path: "EmptyPathTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: ".swiftlint.yml")
        try text.write(to: file, atomically: true, encoding: .utf8)
        try body(file)
        return try String(contentsOf: file, encoding: .utf8)
    }

    @Test("a save that changes something else leaves an empty path as written", arguments: ["included", "excluded"], [
        " \"\"", " [Sources, '']", "\n  - Sources # ours\n  - \"\"", "\n  - ''",
    ])
    func saveKeepsEmptyPath(key: String, value: String) throws {
        let yaml = "# paths\n\(key):\(value)\n"
        let saved = try changed(yaml) { file in
            var config = try Engine.loadConfig(at: file)
            config.disabledRules = ["todo"]
            try Engine.save(config, to: file)
        }
        #expect(saved.hasPrefix(yaml))
        #expect(try Engine.parse(saved).disabledRules == ["todo"])
    }

    @Test("an empty path is read, on its own too, and is the same once the file is written anew",
          arguments: [("''", [""]), ("[Sources, '']", ["Sources", ""])])
    func emptyPathIsRead(value: String, paths: [String]) throws {
        let config = try Engine.parse("included: \(value)\nexcluded: \(value)\n")
        for read in [config, try Engine.parse(Engine.serialize(config))] {
            #expect(read.included == paths)
            #expect(read.excluded == paths)
        }
    }

    @Test("an import joins its paths to an empty one", arguments: ["included", "excluded"])
    func mergeKeepsEmptyPath(key: String) throws {
        let imported = "\(key): [Sources]\n"
        let preview = ConfigImportPreview(
            sourceURL: try #require(URL(string: "https://example.com/swiftlint.yml")),
            fetchedYAML: imported,
            parsedConfig: try Engine.parse(imported),
            validationErrors: [],
            diffs: [:]
        )
        let saved = try changed("\(key): ''\n") { file in
            try ConfigImportService().applyImport(preview: preview, mode: .merge, to: file)
        }
        let config = try Engine.parse(saved)
        #expect((key == "included" ? config.included : config.excluded) == ["", "Sources"])
    }

    @Test("the change summary and Compare Configs show an empty path in quotes")
    func emptyPathIsShown() throws {
        let without = "included: [Sources]\n"
        let with = "included: [Sources, '']\nexcluded: ['', Pods]\n"
        let changes = try Engine.diff(from: Engine.parse(without), to: Engine.parse(with)).changes
        #expect(changes?.pathChanges == ["Now excluded: \"\", Pods", "Now included: \"\""])

        _ = try changed(without) { first in
            _ = try changed(with) { second in
                let result = try ConfigComparisonService()
                    .compare(config1: first, label1: "Server", config2: second, label2: "Client", knownRules: [])
                #expect(result.pathDifferences == [
                    "Excluded only in Client: \"\", Pods", "Included only in Client: \"\"",
                ])
            }
        }
    }
}
