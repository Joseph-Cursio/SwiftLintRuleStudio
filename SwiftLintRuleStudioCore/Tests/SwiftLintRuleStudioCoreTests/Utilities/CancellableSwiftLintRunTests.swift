//
//  CancellableSwiftLintRunTests.swift
//  SwiftLintRuleStudioTests
//
//  A simulation lint's process ends when the audit waiting on it is cancelled.
//

import Foundation
@testable import SwiftLintCLIBackend
import SwiftLintCLISeam
import Testing

struct CancellableSwiftLintRunTests {
    /// How many seconds a process that would run for 120 may take to be stopped. That takes well under one, but among
    /// the whole suite a test can wait more than ten for its turn.
    private static let stoppedWithin: TimeInterval = 60

    @Test("Cancelling the caller terminates the process and throws CancellationError")
    func cancellationTerminatesTheProcess() async throws {
        let started = Date()
        let run = Task {
            try await CancellableSwiftLintRun.run(
                binary: URL(fileURLWithPath: "/bin/sleep"),
                arguments: ["120"],
                workingDirectory: FileManager.default.temporaryDirectory,
                timeoutSeconds: 120
            )
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        run.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await run.value
        }
        #expect(Date().timeIntervalSince(started) < Self.stoppedWithin, "the 120-second process was stopped")
    }

    @Test("A process that ignores SIGTERM is killed")
    func ignoredTerminationIsEscalated() async throws {
        // `exec` keeps the shell's pid, with TERM still ignored, so only SIGKILL ends it.
        let started = Date()
        let run = Task {
            try await CancellableSwiftLintRun.run(
                binary: URL(fileURLWithPath: "/bin/sh"),
                arguments: ["-c", "trap '' TERM; exec sleep 120"],
                workingDirectory: FileManager.default.temporaryDirectory,
                timeoutSeconds: 120
            )
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        run.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await run.value
        }
        #expect(Date().timeIntervalSince(started) < Self.stoppedWithin, "the process ignoring SIGTERM was killed")
    }

    @Test("A lint run through the shell, as when swiftlint is found only on its PATH, is cancellable too")
    func shellRunIsCancellable() async throws {
        let started = Date()
        let run = Task {
            try await CancellableSwiftLintRun.run(
                binary: URL(fileURLWithPath: "/bin/zsh"),
                arguments: ["-c", "sleep 120"],
                workingDirectory: FileManager.default.temporaryDirectory,
                timeoutSeconds: 120
            )
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        run.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await run.value
        }
        #expect(Date().timeIntervalSince(started) < Self.stoppedWithin, "the shell and its command were stopped")
    }

    @Test("The process runs with PWD naming its working directory, which SwiftLint fills ${PWD} from")
    func workingDirectoryIsInPWD() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PWDTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let output = try await CancellableSwiftLintRun.run(
            binary: URL(fileURLWithPath: "/usr/bin/printenv"),
            arguments: ["PWD"],
            workingDirectory: folder,
            timeoutSeconds: 60
        )

        #expect(String(data: output, encoding: .utf8) == folder.path + "\n")
    }

    @Test("A process that finishes returns its output")
    func finishedProcessReturnsOutput() async throws {
        let output = try await CancellableSwiftLintRun.run(
            binary: URL(fileURLWithPath: "/bin/echo"),
            arguments: ["[]"],
            workingDirectory: FileManager.default.temporaryDirectory,
            timeoutSeconds: 60
        )

        #expect(String(data: output, encoding: .utf8) == "[]\n")
    }

    @Test("An exit code SwiftLint treats as failure is an execution failure")
    func failingProcessThrows() async throws {
        await #expect(throws: SwiftLintError.self) {
            _ = try await CancellableSwiftLintRun.run(
                binary: URL(fileURLWithPath: "/usr/bin/false"),
                arguments: [],
                workingDirectory: FileManager.default.temporaryDirectory,
                timeoutSeconds: 60
            )
        }
    }

    /// What a run of the shell `script` fails with: `notFound`, or the execution failure's message.
    private func failure(of script: String) async throws -> String? {
        do {
            _ = try await CancellableSwiftLintRun.run(
                binary: URL(fileURLWithPath: "/bin/sh"),
                arguments: ["-c", script],
                workingDirectory: FileManager.default.temporaryDirectory,
                timeoutSeconds: 60
            )
            return nil
        } catch SwiftLintError.notFound {
            return "notFound"
        } catch SwiftLintError.executionFailed(let message) {
            return message
        }
    }

    @Test("A failure says why: not found for exit code 127, else what the process wrote to stderr, else the code")
    func failureSaysWhy() async throws {
        #expect(try await failure(of: "exit 127") == "notFound")
        #expect(try await failure(of: "echo ' no such rule ' >&2; exit 1") == "swiftlint failed: no such rule")
        #expect(try await failure(of: "exit 3") == "exit code 3")
    }

    @Test("A crash is told from a failure, whether of the process or of one a wrapper ran")
    func crash() async throws {
        #expect(try await failure(of: "echo 'Linting' >&2; kill -TRAP $$") == "swiftlint crashed: Linting")
        #expect(try await failure(of: "kill -INT $$") == "swiftlint crashed: exit code 130")
        #expect(try await failure(of: "exit 133") == "swiftlint crashed: exit code 133")
    }
}
