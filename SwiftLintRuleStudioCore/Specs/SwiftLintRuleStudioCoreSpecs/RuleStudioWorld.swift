import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// What one scenario has set up. Each scenario gets its own, and nothing in it is shared, so scenarios can run in
/// parallel.
final class RuleStudioWorld {
    /// The file `Given the .swiftlint.yml:` wrote, as the app reads it.
    private(set) var config: YAMLConfigurationEngine.YAMLConfig?

    /// `nonisolated` because the scenario runner makes each world off the main actor.
    nonisolated init() {
        // Every scenario starts with nothing set up.
    }

    /// `Given the .swiftlint.yml:`. A file the app can't read fails the step, saying why.
    func write(_ yaml: String) throws {
        do {
            config = try YAMLConfigurationEngine.parse(yaml)
        } catch {
            throw StepFailure("The app can't read the .swiftlint.yml: \(error.localizedDescription)")
        }
    }

    func requireConfig() throws -> YAMLConfigurationEngine.YAMLConfig {
        guard let config else {
            throw StepFailure("No .swiftlint.yml yet: a scenario starts with \"Given the .swiftlint.yml:\".")
        }
        return config
    }
}
