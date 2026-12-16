import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// What one scenario has set up. Each scenario gets its own, and nothing in it is shared, so scenarios can run in
/// parallel.
final class RuleStudioWorld {
    /// The text of the .swiftlint.yml: what `Given the .swiftlint.yml:` wrote, until a repair rewrites it.
    private(set) var text: String?
    /// The same file as the app reads it.
    private(set) var config: YAMLConfigurationEngine.YAMLConfig?

    /// `nonisolated` because the scenario runner makes each world off the main actor.
    nonisolated init() {
        // Every scenario starts with nothing set up.
    }

    /// `Given the .swiftlint.yml:`. A file the app can't read fails the step, saying why.
    func write(_ yaml: String) throws {
        do {
            config = try YAMLConfigurationEngine.parse(yaml)
            text = yaml
        } catch {
            throw StepFailure("The app can't read the .swiftlint.yml: \(error.localizedDescription)")
        }
    }

    /// `When the app repairs the file`. What Review Fix… does once the preview is accepted: the repaired config is
    /// saved over the file, which is then read back. The file is in a folder of its own, removed afterwards.
    func repair() throws {
        let current = try requireConfig()
        guard ConfigRuleListsProblem(current) != nil else {
            throw StepFailure("The app finds nothing to repair in the .swiftlint.yml, so it offers no repair.")
        }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("RuleStudioSpecs-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(".swiftlint.yml")
        try text?.write(to: file, atomically: true, encoding: .utf8)
        do {
            try YAMLConfigurationEngine.save(current.normalizedRuleLists(), to: file, createBackup: false)
        } catch {
            throw StepFailure("The app can't save its repair: \(error.localizedDescription)")
        }
        try write(String(contentsOf: file, encoding: .utf8))
    }

    func requireConfig() throws -> YAMLConfigurationEngine.YAMLConfig {
        guard let config else {
            throw StepFailure("No .swiftlint.yml yet: a scenario starts with \"Given the .swiftlint.yml:\".")
        }
        return config
    }
}
