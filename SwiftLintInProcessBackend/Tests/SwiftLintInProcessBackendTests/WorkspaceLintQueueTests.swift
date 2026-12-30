import Foundation
import os
@testable import SwiftLintInProcessBackend
import Testing

/// A save starts a lint, and in-process one can't be stopped. Quick saves mustn't pile them up.
struct WorkspaceLintQueueTests {
    /// Holds a lint, which is synchronous, until the test lets it go.
    private final class Gate: Sendable {
        private let entered = DispatchSemaphore(value: 0)
        private let released = DispatchSemaphore(value: 0)

        func hold() {
            entered.signal()
            released.wait()
        }

        func waitUntilHeld() async {
            await withCheckedContinuation { continuation in
                DispatchQueue.global().async {
                    self.entered.wait()
                    continuation.resume()
                }
            }
        }

        func release() { released.signal() }
    }

    private static func lint(_ name: String, into log: OSAllocatedUnfairLock<[String]>) -> @Sendable () -> Data {
        {
            log.withLock { $0.append(name) }
            return Data(name.utf8)
        }
    }

    @Test("a lint waits for the one before it, and gets its own result")
    func oneAtATime() async throws {
        let queue = WorkspaceLintQueue()
        let gate = Gate()
        let log = OSAllocatedUnfairLock<[String]>(initialState: [])
        let first = Task {
            try await queue.run {
                gate.hold()
                return Self.lint("first", into: log)()
            }
        }
        await gate.waitUntilHeld()
        let second = Task { try await queue.run(Self.lint("second", into: log)) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(log.withLock { $0 }.isEmpty)
        gate.release()

        #expect(try await second.value == Data("second".utf8))
        #expect(try await first.value == Data("first".utf8))
        #expect(log.withLock { $0 } == ["first", "second"])
    }

    @Test("one that is cancelled while it waits never starts, and the next one does")
    func cancelledWhileWaiting() async throws {
        let queue = WorkspaceLintQueue()
        let gate = Gate()
        let log = OSAllocatedUnfairLock<[String]>(initialState: [])
        let first = Task {
            try await queue.run {
                gate.hold()
                return Data()
            }
        }
        await gate.waitUntilHeld()
        let second = Task { try await queue.run(Self.lint("second", into: log)) }
        try await Task.sleep(for: .milliseconds(50))
        second.cancel()
        let third = Task { try await queue.run(Self.lint("third", into: log)) }
        gate.release()

        _ = try await (first.value, third.value)
        await #expect(throws: CancellationError.self) { try await second.value }
        #expect(log.withLock { $0 } == ["third"])
    }

    @Test("a lint that waits says that it starts only once it does")
    func startsAfterWaiting() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("queue-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try "let value = 1\n".write(to: folder.appendingPathComponent("A.swift"), atomically: true, encoding: .utf8)
        let backend = SwiftLintInProcessActor()
        let gate = Gate()
        let log = OSAllocatedUnfairLock<[String]>(initialState: [])
        let lint = { @Sendable (name: String, holds: Bool) in
            try await backend.executeLintCommand(
                configPath: nil,
                workspacePath: folder,
                onStart: {
                    log.withLock { $0.append(name) }
                    if holds { gate.hold() }
                },
                progress: { _ in }
            )
        }
        let first = Task { try await lint("first", true) }
        await gate.waitUntilHeld()
        let second = Task { try await lint("second", false) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(log.withLock { $0 } == ["first"])
        gate.release()

        _ = try await (first.value, second.value)
        #expect(log.withLock { $0 } == ["first", "second"])
    }

    @Test("a lint that fails doesn't hold up the next one")
    func failure() async throws {
        struct Failure: Error {}
        let queue = WorkspaceLintQueue()

        await #expect(throws: Failure.self) { _ = try await queue.run { throw Failure() } }
        #expect(try await queue.run { Data("next".utf8) } == Data("next".utf8))
    }
}
