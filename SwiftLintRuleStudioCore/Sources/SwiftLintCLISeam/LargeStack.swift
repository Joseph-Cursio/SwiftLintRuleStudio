//
//  LargeStack.swift
//  SwiftLintRuleStudio
//
//  Runs a deeply recursive function where it has room
//

import Foundation

/// A thread of its own with a stack far larger than the 512 KB of a background thread.
enum LargeStack {
    /// Memory is used only for the part of the stack that is.
    private static let size = 64 << 20

    /// What `body` returns or throws. The calling thread waits for it.
    static func run<Value>(_ body: () throws -> Value) throws -> Value {
        try withoutActuallyEscaping(body) { body in
            let job = Job(body: body)
            let thread = Thread { job.run() }
            thread.stackSize = size
            thread.qualityOfService = Thread.current.qualityOfService
            thread.start()
            return try job.result()
        }
    }

    /// Hands `body` to the thread and its result back. Only one of the two threads runs at a time.
    private final class Job<Value>: @unchecked Sendable {
        private var body: (() throws -> Value)?
        private var outcome: Result<Value, any Error>?
        private let done = DispatchSemaphore(value: 0)

        init(body: @escaping () throws -> Value) {
            self.body = body
        }

        func run() {
            outcome = body.map { body in Result { try body() } }
            // `withoutActuallyEscaping` wants the closure gone by the time the caller goes on.
            body = nil
            done.signal()
        }

        func result() throws -> Value {
            done.wait()
            guard let outcome else { preconditionFailure("The thread has run the body by now.") }
            return try outcome.get()
        }
    }
}
