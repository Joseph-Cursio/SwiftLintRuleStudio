import Foundation

/// The workspace lints, one at a time.
///
/// SwiftLint can't be interrupted mid-lint, and one lint keeps every core busy. The app lints after each change to the
/// configuration, so several quick changes would leave as many lints of the same files running side by side. Here each
/// waits for the one before, and one whose caller is cancelled while it waits never starts. Waiting costs a lint
/// nothing: beside another, it would get only part of the processor.
final class WorkspaceLintQueue: @unchecked Sendable {
    private let lock = NSLock()
    /// Done once the lint that was asked for last is, or never will be.
    private var last: Task<Void, Never>?

    /// Runs `lint` on the cooperative pool once the lints before it are done, and returns what it returns. Throws
    /// `CancellationError` if the caller is cancelled before `lint` starts. Once started, it runs to its end.
    func run(_ lint: @escaping @Sendable () throws -> Data) async throws -> Data {
        let task = enqueue(lint)
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func enqueue(_ lint: @escaping @Sendable () throws -> Data) -> Task<Data, Error> {
        lock.withLock {
            let previous = last
            let task = Task.detached(priority: .userInitiated) {
                await previous?.value
                try Task.checkCancellation()
                return try lint()
            }
            last = Task.detached { _ = await task.result }
            return task
        }
    }
}
