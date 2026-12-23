import Foundation
import Gherkin

/// The git repository a scenario's project is in, made with `/usr/bin/git`, that of Xcode or its Command Line Tools,
/// which the app runs too.
/// A branch gets its files without being checked out, so the project's own files stay as the scenario wrote them.
final class ScenarioRepository {
    /// What is at a path in a commit.
    enum Entry {
        case file(String)
        /// A symbolic link, by the path written in it.
        case link(to: String)
    }

    /// What the commands below print goes nowhere, except why one fails.
    private static let git = URL(fileURLWithPath: "/usr/bin/git")

    private let folder: URL
    /// The way from the repository's top folder to the project's, with a slash after it unless they are the same.
    private let projectPath: String
    /// The files committed to each branch and tag, by their path from the repository's top folder.
    private var committed: [String: [String: Entry]] = [:]

    /// A repository in `folder`, with an empty commit on `branch`, which is checked out.
    init(in folder: URL, projectPath: String, branch: String) async throws {
        self.folder = folder
        self.projectPath = projectPath
        try await run(["init", "--quiet", "--initial-branch", branch])
        try await commit([:], to: "refs/heads/\(branch)")
    }

    /// Commits `entry` at `path`, read from the project's folder, beside the files `reference` has.
    func write(_ entry: Entry, to path: String, on reference: String) async throws {
        let place = URL(fileURLWithPath: "/top/\(projectPath)\(path)").standardizedFileURL.path
        guard place.hasPrefix("/top/") else {
            throw StepFailure("\(path) is outside the git repository.")
        }
        var files = committed[reference] ?? [:]
        files[String(place.dropFirst("/top/".count))] = entry
        try await commit(files, to: reference)
        committed[reference] = files
    }

    /// Makes what `tag` names the current commit, so no branch is. `git checkout` would do that too, but change the
    /// project's files. It leaves the same note, which git reads to say where HEAD is detached.
    func checkOut(tag: String) async throws {
        let note = "checkout: moving from main to \(tag)"
        try await run(["update-ref", "--no-deref", "-m", note, "HEAD", "refs/tags/\(tag)"])
    }

    /// Makes `files`, and no others, the content of `reference`, in one commit with none before it.
    private func commit(_ files: [String: Entry], to reference: String) async throws {
        var stream = "commit \(reference)\ncommitter Specs <specs@example.com> 0 +0000\ndata 0\n\n"
        for (path, entry) in files.sorted(by: { $0.key < $1.key }) {
            let (mode, text) = switch entry {
            case let .file(text): ("100644", text)
            case let .link(target): ("120000", target)
            }
            stream += "M \(mode) inline \(path)\ndata \(text.utf8.count)\n\(text)\n"
        }
        try await run(["fast-import", "--quiet", "--force"], input: stream)
    }

    /// Runs git in the folder. Its environment is made here, not taken over: with a `GIT_DIR` in it, as in a hook that
    /// runs the tests, git would change that repository instead. The user's own settings stay out of it too.
    private func run(_ arguments: [String], input: String = "") async throws {
        let inputFile = folder.appendingPathComponent(".git-input-\(UUID().uuidString)")
        try input.write(to: inputFile, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: inputFile) }

        let process = Process()
        process.executableURL = Self.git
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.environment = [
            "PATH": "/usr/bin:/bin",
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_SYSTEM": "/dev/null",
            "GIT_COMMITTER_NAME": "Specs",
            "GIT_COMMITTER_EMAIL": "specs@example.com",
        ]
        let errors = Pipe()
        process.standardInput = try FileHandle(forReadingFrom: inputFile)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        let status = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
        guard status == 0 else {
            let message = String(bytes: errors.fileHandleForReading.availableData, encoding: .utf8) ?? ""
            throw StepFailure("git \(arguments[0]) failed: \(message)")
        }
    }
}
