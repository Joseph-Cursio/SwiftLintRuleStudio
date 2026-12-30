import Foundation
// Scoped imports: pull ONLY the seam symbols from Core. A broad import would make
// `Rule`/`RuleRegistry`/`Configuration` ambiguous, since Core declares its own.
import class SwiftLintCLISeam.HeldSecurityScopes
import struct SwiftLintCLISeam.LintProgress
import typealias SwiftLintCLISeam.LintProgressHandler
import enum SwiftLintCLISeam.MutualReferences
import protocol SwiftLintCLISeam.SwiftLintCLIProtocol
import enum SwiftLintCLISeam.SwiftLintError
import SwiftLintFramework

/// In-process SwiftLint backend for the sandboxed (Mac App Store) app target.
///
/// Conforms to the same `SwiftLintCLIProtocol` seam as the subprocess
/// `SwiftLintCLIActor`, but links SwiftLintFramework and lints in-process — no
/// external `swiftlint` binary, no `xcrun`, no sourcekitd.
///
/// Why the env vars (see the sandbox spike): SwiftLint eagerly probes SourceKit
/// for the Swift compiler version on the first lint (`SwiftVersion.current`),
/// which under the App Sandbox shells out to `xcrun` (blocked) and then fails to
/// load `sourcekitd` from outside the app container. `SWIFTLINT_DISABLE_SOURCEKIT`
/// makes SwiftLint skip that probe and gracefully skip the ~12 SourceKit rules;
/// `SWIFTLINT_SWIFT_VERSION` supplies the version so rule gating stays correct.
/// A GUI `.app` doesn't inherit shell env, so these are set via `setenv` at
/// startup, before any SwiftLintFramework symbol is touched.
/// Declared as a `final class` rather than an `actor`, deliberately. It has no mutable
/// stored state of its own — only constants and function-local values — so there is nothing for
/// actor isolation to serialize, and the isolation was decorative. It also has to conform to
/// `SwiftLintCLIProtocol`, which is `nonisolated` so that every backend and test double can
/// implement it; an actor conforming to that seam is accepted by one Swift version and
/// rejected by another, and this type gains nothing by sitting on that fault line.
public final class SwiftLintInProcessActor: SwiftLintCLIProtocol {

    /// The Swift version this app is built against. SwiftLint uses it to gate
    /// version-specific rules. Keep in sync with the toolchain on version bumps.
    static let pinnedSwiftVersion = "6.3.3"

    /// Runs exactly once (thread-safe lazy static), before any SwiftLintFramework
    /// symbol is touched. Sets the sandbox-safety env vars, then registers the
    /// rule set — the CLI's one-shot `registerAllRulesOnce()` is `package`-scoped,
    /// so we use the public `register(rules:)` with the same rules (``allRules``).
    private static let bootstrap: Void = {
        setenv("SWIFTLINT_DISABLE_SOURCEKIT", "1", 1)
        setenv("SWIFTLINT_SWIFT_VERSION", pinnedSwiftVersion, 1)
        RuleRegistry.shared.register(rules: allRules)
    }()

    /// Force the one-time bootstrap now. The Explorer app should call this at
    /// launch so the env vars are set well before the first lint; the actor also
    /// triggers it defensively on every entry point.
    public static func prepare() {
        _ = bootstrap
    }

    /// The security scopes each lint keeps open until it's done; see ``HeldSecurityScopes``.
    private let securityScopes: HeldSecurityScopes

    /// Keeps the lints of a workspace from running side by side. The app has one backend.
    private let workspaceLints = WorkspaceLintQueue()

    public init(securityScopes: HeldSecurityScopes = .shared) {
        self.securityScopes = securityScopes
    }

    // MARK: - SwiftLintCLIProtocol

    /// The SwiftLint fork has the fix for them; see `Package.swift`.
    public var mutualReferences: MutualReferences { .usedOnEveryRun }

    public func detectSwiftLintPath() throws -> URL {
        // No external binary — SwiftLint is linked in-process.
        URL(fileURLWithPath: "in-process/SwiftLintFramework")
    }

    public func getVersion() throws -> String {
        Self.prepare()
        return Version.current.value
    }

    public func executeLintCommand(configPath: URL?, workspacePath: URL) async throws -> Data {
        try await executeLintCommand(configPath: configPath, workspacePath: workspacePath) { _ in }
    }

    public func executeLintCommand(
        configPath: URL?,
        workspacePath: URL,
        progress: @escaping LintProgressHandler
    ) async throws -> Data {
        try await executeLintCommand(
            configPath: configPath, workspacePath: workspacePath, onStart: {}, progress: progress
        )
    }

    /// Lints the workspace as SwiftLint run in it does — its `.swiftlint.yml` and the nested
    /// configs beneath it — as the subprocess backend's `.effective` mode does. `configPath`
    /// isn't forced: the app names only the workspace's own `.swiftlint.yml`, which SwiftLint
    /// finds anyway, and forcing it would turn the nested configs off.
    public func executeLintCommand(
        configPath _: URL?,
        workspacePath: URL,
        onStart: @escaping @Sendable () -> Void,
        progress: @escaping LintProgressHandler
    ) async throws -> Data {
        // SwiftLint lints synchronously and keeps every core busy. As a synchronous witness
        // for this async requirement, the lint ran on the caller's executor — the main actor
        // when the UI called in — and froze the app until it finished. The queue runs it on
        // the cooperative pool instead, so the UI stays live and can show progress.
        try await workspaceLints.run { [securityScopes] in
            onStart()
            // A workspace closed or replaced meanwhile stays readable until the lint is done.
            return try securityScopes.keepingOpen {
                try Self.lint(configPath: nil, workspacePath: workspacePath, progress: progress)
            }
        }
    }

    /// Lints a rule simulation's mirror, as ``executeLintCommand(configPath:workspacePath:)``
    /// does with no config path — except that a cancelled caller stops waiting at once. The lint
    /// can't be interrupted, so it runs on and its result is discarded; see ``InFlightLints``.
    /// With `onlyRule`, that rule runs alone, as with `swiftlint lint --only-rule`.
    public func executeSimulationLintCommand(workspacePath: URL, onlyRule: String?) async throws -> Data {
        try await Self.simulationLints.run(at: workspacePath) { [securityScopes] in
            try securityScopes.keepingOpen {
                try Self.lint(configPath: nil, workspacePath: workspacePath, onlyRule: onlyRule)
            }
        }
    }

    public func waitForAbandonedLints(at workspacePath: URL) async {
        await Self.simulationLints.waitForLints(at: workspacePath)
    }

    /// Shared by every instance: a lint outlives the backend that started it.
    private static let simulationLints = InFlightLints()

    /// Lints `workspacePath` the way `swiftlint lint` run in that directory would:
    ///
    /// - Without `configPath` — the workspace analysis and rule simulation — the workspace's
    ///   `.swiftlint.yml` and the nested configs beneath it apply, as in the subprocess
    ///   backend's `.effective` mode.
    /// - With one, that config applies alone, as with `--config`: the subprocess backend's
    ///   `.rootConfigOnly` mode, kept for reasoning about one config by itself. Nothing in the
    ///   app lints this way yet.
    ///
    /// Either way the root config's `strict`, `lenient`, `baseline` and `warning_threshold` apply
    /// to every file, and a nested config's don't, as in `swiftlint lint` (see ``ReportFilter``).
    ///
    /// `onlyRule` runs that rule alone, as `--only-rule` does. `progress` hears once the files
    /// are found, then again as each one is linted.
    static func lint(
        configPath: URL?,
        workspacePath: URL,
        onlyRule: String? = nil,
        progress: LintProgressHandler = { _ in }
    ) throws -> Data {
        prepare()
        // SwiftLint looks for `.swiftlint.yml`, and stops its nested-config search, at the
        // working directory. The app's isn't the workspace, so override it for this lint.
        return try CurrentWorkingDirectory.$url.withValue(workingDirectory(for: workspacePath)) {
            try lintInWorkspace(
                configPath: configPath,
                workspacePath: workspacePath,
                onlyRule: onlyRule,
                progress: progress
            )
        }
    }

    /// The folder `swiftlint` finds itself in when it runs in `workspacePath`: the real one, where the workspace was
    /// opened through a symlink. Its configs' paths, such as `excluded`, start there, and the files keep the path it is
    /// given. A path that only lacks the `/private` in front stays as it is.
    ///
    /// So does one of a workspace without a config of its own: from the real folder, SwiftLint would go on to the
    /// configs above the workspace, which the sandboxed app can see but not read.
    private static func workingDirectory(for workspacePath: URL) -> URL {
        let opened = workspacePath.standardizedFileURL.path
        let config = workspacePath.appendingPathComponent(Configuration.defaultFileName).path
        guard FileManager.default.fileExists(atPath: config), let resolved = realpath(opened, nil) else {
            return workspacePath
        }
        defer { free(resolved) }
        let real = String(cString: resolved)
        return real == opened || real == "/private" + opened
            ? workspacePath
            : URL(fileURLWithPath: real, isDirectory: true)
    }

    /// The body of `lint`, run with the working directory set to the workspace.
    private static func lintInWorkspace(
        configPath: URL?,
        workspacePath: URL,
        onlyRule: String?,
        progress: LintProgressHandler
    ) throws -> Data {
        let (root, fileGraph) = try withConfigurationCaches {
            try InProcessConfiguration.root(
                configPath: configPath,
                workspacePath: URL.cwd,
                onlyRule: onlyRule
            )
        }
        // `swiftlint lint` reads the baseline before it walks the files.
        let report = try ReportFilter(root: root)
        // A link SwiftLint's file walk follows round for ever overflows the stack, and
        // in-process that ends the app; the `swiftlint` process just dies.
        try SymlinkLoopCheck.check(root, workspacePath: workspacePath)
        let files = root.lintableFiles(
            inPath: workspacePath,
            forceExclude: false,
            excludeByPrefix: false
        )
        // `swiftlint lint` fails when there is nothing to lint, unless the config sets
        // `allow_zero_lintable_files` (Configuration+CommandLine's `groupFiles`). This
        // returned no violations instead, so a folder nobody linted read as clean — and in
        // a rule simulation, every rule read as safe to enable. Done for every lint, not
        // just simulations, so both editions say the same thing about the same folder.
        if files.isEmpty, !root.allowZeroLintableFiles {
            throw SwiftLintError.executionFailed(
                message: "No lintable files found at paths: '\(workspacePath.path)'"
            )
        }
        let configurations: [Configuration]
        if configPath == nil {
            let nested = try NestedConfigurations(for: files, root: root, fileGraph: fileGraph)
            configurations = try withConfigurationCaches { try nested.configurations(for: files) }
        } else {
            configurations = files.map { _ in root }
        }
        for configuration in configurations {
            try InProcessConfiguration.checkCustomRules(of: configuration)
        }
        progress(LintProgress(filesLinted: 0, totalFiles: files.count))
        let storage = RuleStorage()
        // Every file is collected before any is linted: collecting rules need what the
        // whole workspace holds before they can judge one file.
        let linters = zip(files, configurations)
            .map { Linter(file: $0, configuration: $1) }
            .map { $0.collect(into: storage) }
        // Each file's violations go through the root config's settings on their own, once
        // every file is linted: a baseline matches one file's at a time.
        let violationsByFile = FileParallelLint.styleViolations(
            of: linters,
            using: storage,
            workspacePath: URL.cwd,
            progress: progress
        )
        var violations = try violationsByFile.flatMap { try report($0) }
        if let thresholdViolation = report.thresholdViolation(for: violations) {
            violations.append(thresholdViolation)
        }
        return Data(jsonReport(for: violations).utf8)
    }

    /// SwiftLint keeps every config it loads from a file, and its answer for every folder it
    /// searches for a nested config, in caches shared by the whole process and keyed by path,
    /// never by contents. `swiftlint` exits after one lint. Here, a lint would see a config as
    /// it was at the first lint of that folder, read what a lint of the same folder still
    /// running put there, and leave every simulated rule's entries until the app quits.
    ///
    /// So a lint makes the calls that use those caches — building its root config, and finding
    /// each file's — in `body`, with the caches to itself: empty when it starts, as in a fresh
    /// process, and emptied when it's done. Its file walks run between, not holding them up.
    static func withConfigurationCaches<T>(_ body: () throws -> T) rethrows -> T {
        try configurationCaches.withLock {
            Configuration.resetCache()
            defer { Configuration.resetCache() }
            return try body()
        }
    }

    private static let configurationCaches = NSLock()

    public func executeRulesCommand() throws -> Data {
        Self.prepare()
        return Data(Self.rulesTable().utf8)
    }

    public func executeRuleDetailCommand(ruleId: String) throws -> Data {
        Self.prepare()
        guard let description = Self.ruleDescription(forID: ruleId) else {
            throw SwiftLintError.executionFailed(message: "Unknown rule: \(ruleId)")
        }
        return Data(Self.ruleDetailText(for: description).utf8)
    }

    public func generateDocsForRule(ruleId: String) throws -> String {
        Self.prepare()
        guard let description = Self.ruleDescription(forID: ruleId) else {
            throw SwiftLintError.executionFailed(message: "Unknown rule: \(ruleId)")
        }
        return Self.markdownDoc(for: description)
    }
}
