//
//  GitRepositoryReader.swift
//  SwiftLintRuleStudio
//
//  What a git repository has on its branches, read without checking anything out
//

import Foundation
import LintStudioCore

/// Reads branches with git, where LintStudioUI's `GitServiceActor` doesn't say enough: it lists a detached HEAD
/// among the branches, and gives a link's path for the text of the file.
actor GitRepositoryReader {
    /// What a commit has at a path. A link is followed, as opening the file would.
    enum Entry: Equatable {
        case file(Data)
        /// A link that leads out of the repository, to this file.
        case outside(URL)
        /// A link to something the commit doesn't have, and the path from the top that it leads to: a file git doesn't
        /// track can be there. Nil if it leads round in a circle.
        case dangling(String?)
        case missing
    }

    private let git = CLIToolActor(
        toolName: "git",
        searchPaths: ["/usr/bin/git"],
        timeoutSeconds: 30,
        successExitCodes: [0]
    )

    /// The local branches of the repository `folder` is in, in the order the user's settings give. `git branch` has a
    /// line for a detached HEAD too, `(HEAD detached at 1.0)` in the user's language, which is left out.
    func branches(at folder: URL) async throws -> [String] {
        try await run(["branch", "--list", "--no-column", "--format=%(refname) %(refname:short)"], in: folder)
            .stdoutString
            .split(separator: "\n")
            .filter { $0.hasPrefix("refs/heads/") }
            .compactMap { $0.split(separator: " ").last.map(String.init) }
    }

    /// The folder at the top of the repository `folder` is in, by its real path.
    func top(of folder: URL) async throws -> URL {
        let output = try await run(["rev-parse", "--show-toplevel"], in: folder).stdoutString
        return URL(fileURLWithPath: output.hasSuffix("\n") ? String(output.dropLast()) : output, isDirectory: true)
    }

    /// What `reference`, a branch, a tag or `HEAD`, has at `path`, read from the folder `top`.
    func entry(at path: String, on reference: String, top: URL) async throws -> Entry {
        let found = try await exactEntry(at: path, on: reference, top: top)
        guard found == .missing || found == .dangling(nil) else { return found }
        // Git finds only a file there under the very name. The disk may find more.
        switch try await destination(of: path, on: reference, top: top) {
        case .circle:
            return .dangling(nil)

        case let .outside(file):
            return .outside(file)

        case let .inside(place, isLinked):
            if case let .file(content) = try await exactEntry(at: place, on: reference, top: top) {
                return .file(content)
            }
            return isLinked ? .dangling(place) : .missing
        }
    }

    /// Where a path leads once each link on the way is followed.
    private enum Destination {
        /// The path from the top, and whether a link led there. It may have no file.
        case inside(String, isLinked: Bool)
        case outside(URL)
        case circle
    }

    /// A file, a folder or a link that a commit has in a folder.
    private struct Item {
        let name: String
        let identifier: String
        let isLink: Bool
    }

    /// Follows `path` one name at a time, as the disk would with `reference` checked out. A Mac's disk mostly finds a
    /// file by its name in another letter case, and always by one with its accents stored another way.
    private func destination(of path: String, on reference: String, top: URL) async throws -> Destination {
        let volume = try? top.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey])
        let options: String.CompareOptions = volume?.volumeSupportsCaseSensitiveNames == false ? .caseInsensitive : []
        var folders: [String] = []
        var names = path.split(separator: "/").map(String.init)
        // As many links as macOS follows.
        var linksLeft = 32
        var isLinked = false
        while !names.isEmpty {
            let name = names.removeFirst()
            guard name != "." else { continue }
            if name == ".." {
                guard folders.popLast() == nil else { continue }
                let rest = ([".."] + names).joined(separator: "/")
                return .outside(top.appendingPathComponent(rest).standardizedFileURL)
            }
            let items = try await items(in: folders.joined(separator: "/"), on: reference, top: top)
            let item = items.first { $0.name.utf8.elementsEqual(name.utf8) }
                ?? items.first { $0.name.compare(name, options: options) == .orderedSame }
            guard let item, item.isLink else {
                folders.append(item?.name ?? name)
                continue
            }
            linksLeft -= 1
            guard linksLeft >= 0 else { return .circle }
            isLinked = true
            let target = try await run(["cat-file", "blob", item.identifier], in: top).stdoutString
            if target.hasPrefix("/") {
                let file = ([target] + names).joined(separator: "/")
                return .outside(URL(fileURLWithPath: file).standardizedFileURL)
            }
            names = target.split(separator: "/").map(String.init) + names
        }
        return .inside(folders.joined(separator: "/"), isLinked: isLinked)
    }

    /// What `reference` has in `folder`, a path from the top, which is empty for the top itself. Nothing if it has no
    /// such folder, or no commit.
    private func items(in folder: String, on reference: String, top: URL) async throws -> [Item] {
        try Task.checkCancellation()
        guard let listed = try? await run(["ls-tree", "-z", "\(reference):\(folder)"], in: top) else { return [] }
        // Each is `<mode> <type> <id>`, a tab and the name.
        return listed.stdoutString.split(separator: "\0").compactMap { item in
            let parts = item.split(separator: "\t", maxSplits: 1)
            let fields = parts[0].split(separator: " ")
            guard parts.count == 2, fields.count == 3 else { return nil }
            return Item(name: String(parts[1]), identifier: String(fields[2]), isLink: fields[0] == "120000")
        }
    }

    /// What is at `path` by that very name. A dangling link's target isn't looked for.
    private func exactEntry(at path: String, on reference: String, top: URL) async throws -> Entry {
        // One line is one question.
        guard !path.contains("\n") else { return .missing }
        let output = try await run(
            ["cat-file", "--batch", "--follow-symlinks"],
            in: top,
            stdin: Data("\(reference):\(path)\n".utf8)
        ).stdout
        // `<id> blob <size>` and the file, or `symlink <size>` and the path it leads to. The others have no file:
        // `dangling <size>` and `loop <size>`, or the question followed by `missing`.
        guard let end = output.firstIndex(of: UInt8(ascii: "\n")) else { return .missing }
        let answer = String(bytes: output[..<end], encoding: .utf8)?.split(separator: " ") ?? []
        guard let size = answer.last.flatMap({ Int($0) }) else { return .missing }
        let content = Data(output[(end + 1)...].prefix(size))
        switch answer.dropLast().last {
        case "blob":
            return .file(content)

        case "symlink":
            guard let target = String(bytes: content, encoding: .utf8) else { return .missing }
            return .outside(URL(fileURLWithPath: target, relativeTo: top).standardizedFileURL)

        case "dangling", "loop":
            return .dangling(nil)

        default:
            return .missing
        }
    }

    private func run(_ arguments: [String], in folder: URL, stdin: Data? = nil) async throws -> CLIToolResult {
        try await git.run(arguments: ["-C", folder.path] + arguments, stdin: stdin)
    }
}
