//
//  SteppedSwiftLint.swift
//  SwiftLintRuleStudioTests
//
//  A SwiftLint whose lints end when the test says so
//

import Foundation
import SwiftLintCLISeam

/// Each lint goes on until the test ends it, or its caller is cancelled. Only the newest one is ended by
/// ``finishLint(reporting:)`` and ``failLint()``: the ones before it are superseded.
public actor SteppedSwiftLint: SwiftLintCLIProtocol {
    /// What a lint ended with ``failLint()`` throws.
    public struct Failure: LocalizedError {
        public var errorDescription: String? { "SwiftLint stopped" }

        public init() {
            // Declared only to make the initializer public.
        }
    }

    /// What ``waitForLints(_:)`` throws, rather than keep the test run waiting for ever.
    public struct NotStarted: LocalizedError {
        let started: Int
        let expected: Int
        public var errorDescription: String? { "Only \(started) of \(expected) lints were started" }
    }

    /// How many lints were started.
    public private(set) var lintCount = 0
    private var running: [Int: CheckedContinuation<Data, any Error>] = [:]

    public init() {
        // Declared only to make the initializer public.
    }

    /// Returns once `count` lints were started in all, or throws ``NotStarted`` after half a minute.
    public func waitForLints(_ count: Int) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while lintCount < count {
            guard ContinuousClock.now < deadline else {
                throw NotStarted(started: lintCount, expected: count)
            }
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    /// Ends the newest lint with one violation of each of `rules`.
    public func finishLint(reporting rules: String...) {
        let report = rules.map { rule in
            #"{"file":"A.swift","line":1,"character":1,"severity":"Warning","rule_id":"\#(rule)","reason":"m"}"#
        }
        end(lintCount, with: .success(Data("[\(report.joined(separator: ","))]".utf8)))
    }

    /// Ends the newest lint with ``Failure``.
    public func failLint() {
        end(lintCount, with: .failure(Failure()))
    }

    private func end(_ lint: Int, with result: Result<Data, any Error>) {
        running.removeValue(forKey: lint)?.resume(with: result)
    }

    public func executeLintCommand(configPath _: URL?, workspacePath _: URL) async throws -> Data {
        lintCount += 1
        let lint = lintCount
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else { return continuation.resume(throwing: CancellationError()) }
                running[lint] = continuation
            }
        } onCancel: {
            Task { await end(lint, with: .failure(CancellationError())) }
        }
    }

    public func detectSwiftLintPath() -> URL { URL(fileURLWithPath: "/usr/bin/true") }
    public func executeRulesCommand() -> Data { Data() }
    public func executeRuleDetailCommand(ruleId _: String) -> Data { Data() }
    public func generateDocsForRule(ruleId _: String) -> String { "" }
    public func getVersion() -> String { "0.0.0" }
}
