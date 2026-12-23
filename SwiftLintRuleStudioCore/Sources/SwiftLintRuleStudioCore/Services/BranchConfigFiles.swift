//
//  BranchConfigFiles.swift
//  SwiftLintRuleStudio
//
//  A project's configs as they would be with another branch checked out
//

import Foundation

/// Where to read the configs of another version of a project, by the paths they have in it.
public struct ConfigFileCopies: Sendable {
    enum Copy: Sendable {
        case file(URL)
        /// That version has no such file.
        case absent
    }

    /// By standardized path. One that isn't here is read from its own place.
    private var copies: [String: Copy] = [:]

    public init() {
        // Of a project that is read as it is.
    }

    subscript(file: URL) -> Copy? {
        get { copies[file.standardizedFileURL.path] }
        set { copies[file.standardizedFileURL.path] = newValue }
    }

    /// What the version has at `file`, or nil for nothing.
    func read(_ file: URL) -> LoadedConfig? {
        let source: URL
        switch self[file] {
        case let .file(copy): source = copy
        case .absent: return nil
        case nil: source = file
        }
        return FileManager.default.fileExists(atPath: source.path) ? LoadedConfig.read(source) : nil
    }
}

/// Copies the configs a branch has into a folder, one at a time.
///
/// They are what the project would have with the branch checked out. So a file the branch lacks is gone only if the
/// commit checked out now has it. One that git doesn't track, such as a config a build step fetches or one in a
/// submodule, stays as it is, and so does one outside the repository.
struct BranchConfigFiles {
    let branch: String
    /// The folder at the top of the repository.
    let top: URL
    /// Where the copies go.
    let folder: URL
    let reader: GitRepositoryReader
    private(set) var copies = ConfigFileCopies()

    init(branch: String, top: URL, folder: URL, reader: GitRepositoryReader) {
        self.branch = branch
        self.top = top
        self.folder = folder
        self.reader = reader
    }

    /// Copies the config at `file`, a path in the project. Gives the file to read, or nil if the branch has none.
    mutating func copyConfig(at file: URL) async throws -> URL? {
        guard let path = pathInRepository(of: file) else { return file }
        guard try await reader.entry(at: path, on: branch, top: top) != .missing else { return nil }
        try await copy(file)
        let source: URL
        switch copies[file] {
        case let .file(copy): source = copy
        case .absent: return nil
        case nil: source = file
        }
        // A link can lead nowhere.
        return FileManager.default.fileExists(atPath: source.path) ? source : nil
    }

    /// Copies each config that `config`, the one at `file`, pulls in, and those they pull in. Which come next is
    /// known only once a file has been read.
    mutating func copyConfigsLinked(from config: YAMLConfig, at file: URL) async throws {
        var asked: Set<String> = []
        while true {
            let linked = ConfigTreeDiscovery.linkedFiles(of: config, at: file, copies: copies)
            guard let next = linked.first(where: { !asked.contains($0.path) }) else { return }
            asked.insert(next.path)
            try await copy(next)
        }
    }

    private mutating func copy(_ file: URL) async throws {
        guard let path = pathInRepository(of: file) else { return }
        switch try await reader.entry(at: path, on: branch, top: top) {
        case let .file(content):
            let copy = folder.appendingPathComponent("\(UUID().uuidString).yml")
            try content.write(to: copy)
            copies[file] = .file(copy)

        case let .outside(target):
            copies[file] = .file(target)

        case let .dangling(target):
            // The link is there, and what it leads to may be a file git doesn't track.
            guard let target, try await isUntracked(target) else {
                copies[file] = .absent
                return
            }
            copies[file] = .file(top.appendingPathComponent(target))

        case .missing:
            if try await !isUntracked(path) { copies[file] = .absent }
        }
    }

    /// Whether what is on disk at `path`, where the branch has nothing, would stay with the branch checked out.
    private func isUntracked(_ path: String) async throws -> Bool {
        try await reader.entry(at: path, on: "HEAD", top: top) == .missing
    }

    /// The path of `file` from the top of the repository, or nil if it is outside. The project can be opened through
    /// a link, so the folders are compared by their real paths, down to the first that is in the repository.
    private func pathInRepository(of file: URL) -> String? {
        let topPath = StoredSpelling.realPath(of: top) ?? top.path
        var ancestor = URL(fileURLWithPath: "/")
        var names = file.standardizedFileURL.pathComponents.dropFirst()
        while let name = names.popFirst(), !names.isEmpty {
            ancestor.appendPathComponent(name)
            guard let real = StoredSpelling.realPath(of: ancestor) else { return nil }
            guard real == topPath || real.hasPrefix(topPath + "/") else { continue }
            let below = real.dropFirst(topPath.count).split(separator: "/").map(String.init)
            return (below + names).joined(separator: "/")
        }
        return nil
    }
}
