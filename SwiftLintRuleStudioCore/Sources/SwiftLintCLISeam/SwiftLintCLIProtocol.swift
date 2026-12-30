//  The SwiftLint CLI seam.
//
//  This file lives in its own target for one reason: the target does **not** set
//  `.defaultIsolation(MainActor.self)`. In Core, which does, every declaration is
//  MainActor-isolated unless it opts out, and these had to carry `nonisolated` to
//  undo a default they never wanted. That opt-out is what put the seam on a
//  compiler fault line — an actor conforming to a `nonisolated` protocol is
//  accepted by one Swift version and rejected by another.
//
//  With no isolation default to undo, there is no keyword, and nothing for two
//  compilers to disagree about. A seam implemented by every backend and every test
//  double should not inherit an app's isolation policy in the first place.

//
//  SwiftLintCLIProtocol.swift
//  SwiftLintRuleStudio
//
//  The backend seam: the protocol and value types that decouple the app from
//  *how* SwiftLint is executed. Concrete backends (subprocess `SwiftLintCLIActor`,
//  or a future in-process implementation) live in their own modules and conform
//  to `SwiftLintCLIProtocol`. Core depends only on this seam, never on a backend.
//

import Foundation

/// Output of a SwiftLint command: standard output, standard error, and the
/// process exit code (which drives the exit-code policy).
public struct SwiftLintCommandOutput: Sendable {
    public let stdout: Data
    public let stderr: Data
    public let exitCode: Int32

    nonisolated public init(stdout: Data, stderr: Data, exitCode: Int32) {
        self.stdout = stdout
        self.stderr = stderr
        self.exitCode = exitCode
    }
}

/// Closure type for running SwiftLint commands. Receives the command name and
/// arguments, returns the command output. Injected in tests to return canned
/// fixtures (including a chosen exit code, which drives the exit-code policy)
/// without launching a process.
public typealias SwiftLintCommandRunner = @Sendable (String, [String]) async throws -> SwiftLintCommandOutput
/// Closure type for checking file existence
public typealias SwiftLintFileExists = @Sendable (String) async -> Bool

/// How far a lint has got: the files it has finished, out of all the files it will lint.
public struct LintProgress: Sendable, Equatable {
    public let filesLinted: Int
    public let totalFiles: Int

    public init(filesLinted: Int, totalFiles: Int) {
        self.filesLinted = filesLinted
        self.totalFiles = totalFiles
    }
}

/// Receives a lint's progress, in order, from whatever thread the lint runs on.
public typealias LintProgressHandler = @Sendable (LintProgress) -> Void

public enum SwiftLintError: LocalizedError, Sendable {
    case notFound
    case invalidVersion
    case executionFailed(message: String)

    public var errorDescription: String? {
        switch self {
        case .notFound:
            return """
            SwiftLint not found. Please install SwiftLint using one of these methods:

            • Homebrew: brew install swiftlint
            • Mint: mint install realm/SwiftLint
            • CocoaPods: Add to your Podfile
            • Direct download: https://github.com/realm/SwiftLint/releases

            After installing, restart SwiftLint Rule Studio.
            """

        case .invalidVersion:
            return "Could not determine SwiftLint version."

        case .executionFailed(let message):
            return "SwiftLint execution failed: \(message)"
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .notFound:
            return "Install SwiftLint using Homebrew: brew install swiftlint"

        default:
            return nil
        }
    }
}

/// Protocol for SwiftLint CLI operations
public protocol SwiftLintCLIProtocol: Sendable {
    /// What the backend's SwiftLint makes of configs that name each other.
    var mutualReferences: MutualReferences { get }

    func detectSwiftLintPath() async throws -> URL
    func executeRulesCommand() async throws -> Data
    func executeRuleDetailCommand(ruleId: String) async throws -> Data
    func generateDocsForRule(ruleId: String) async throws -> String
    func executeLintCommand(configPath: URL?, workspacePath: URL) async throws -> Data
    /// Lints as ``executeLintCommand(configPath:workspacePath:)`` does, reporting each file as
    /// it finishes.
    func executeLintCommand(
        configPath: URL?,
        workspacePath: URL,
        progress: @escaping LintProgressHandler
    ) async throws -> Data
    /// Lints as ``executeLintCommand(configPath:workspacePath:progress:)`` does, calling `onStart` right before
    /// SwiftLint starts to read files, which a backend that lints one workspace at a time may put off.
    func executeLintCommand(
        configPath: URL?,
        workspacePath: URL,
        onStart: @escaping @Sendable () -> Void,
        progress: @escaping LintProgressHandler
    ) async throws -> Data
    func getVersion() async throws -> String

    /// Lints a rule simulation's throwaway mirror at `workspacePath`, discovering its
    /// configs from there as `executeLintCommand(configPath: nil, workspacePath:)` does.
    ///
    /// Apart from analysis because a simulation lints a fresh path for every rule: a cache
    /// written for it is never read again, and an audit cancelled midway should stop the lint
    /// it is waiting on rather than see it through.
    ///
    /// - Parameter onlyRule: The one rule to run, as `swiftlint lint --only-rule` does, or nil
    ///   for every rule the configs enable. The configs still decide where the rule is off
    ///   and how it is configured; a simulation that measures one rule needs no others.
    func executeSimulationLintCommand(workspacePath: URL, onlyRule: String?) async throws -> Data

    /// Returns once no lint the backend stopped waiting on — because its caller was cancelled —
    /// is still reading `workspacePath`, so the mirror there can be removed safely.
    func waitForAbandonedLints(at workspacePath: URL) async
}

public extension SwiftLintCLIProtocol {
    /// As the `swiftlint` command does.
    var mutualReferences: MutualReferences { .usedOnSomeRuns }

    /// Reports nothing. A backend that only sees SwiftLint's output once the lint has
    /// finished — the subprocess one — has no progress to give.
    func executeLintCommand(
        configPath: URL?,
        workspacePath: URL,
        // swiftlint:disable:next unneeded_escaping - must match the requirement it implements
        progress _: @escaping LintProgressHandler
    ) async throws -> Data {
        try await executeLintCommand(configPath: configPath, workspacePath: workspacePath)
    }

    /// Starts at once.
    func executeLintCommand(
        configPath: URL?,
        workspacePath: URL,
        // swiftlint:disable:next unneeded_escaping - must match the requirement it implements
        onStart: @escaping @Sendable () -> Void,
        progress: @escaping LintProgressHandler
    ) async throws -> Data {
        onStart()
        return try await executeLintCommand(configPath: configPath, workspacePath: workspacePath, progress: progress)
    }

    /// A backend with nothing to set apart for a simulation lints it like analysis, every rule
    /// the configs enable.
    func executeSimulationLintCommand(workspacePath: URL, onlyRule _: String?) async throws -> Data {
        try await executeLintCommand(configPath: nil, workspacePath: workspacePath)
    }

    /// A backend that always sees its lints through has none to wait for.
    func waitForAbandonedLints(at _: URL) {
        // Nothing to wait for.
    }
}
