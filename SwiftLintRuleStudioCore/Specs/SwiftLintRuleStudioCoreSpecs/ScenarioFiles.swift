import Foundation

/// The files of one scenario, in a folder of their own that goes when the scenario does: the project the app has open,
/// and whatever the app keeps outside it. The folder is in the user's caches, unless the scenario asks for a temporary
/// one: those are under `/private`, where SwiftLint treats some projects differently.
nonisolated final class ScenarioFiles: Sendable {
    private let folder: URL

    /// The folder of the project the app has open.
    var project: URL { folder.appendingPathComponent("Project", isDirectory: true) }

    /// The folder of a project beside that one, or of that one itself.
    func folder(named name: String) -> URL {
        folder.appendingPathComponent(name, isDirectory: true)
    }

    /// The project's own .swiftlint.yml.
    var config: URL { project.appendingPathComponent(".swiftlint.yml") }

    /// Where the app keeps its backups, outside the project.
    var backups: URL { folder.appendingPathComponent("Backups", isDirectory: true) }

    /// Where the app keeps the violations.
    var violations: URL { folder.appendingPathComponent("violations.db") }

    /// The project starts as an empty folder. If it can't be made, the first file written to it fails.
    init(inTemporaryFolder isTemporary: Bool = false) {
        let place = isTemporary ? FileManager.default.temporaryDirectory : URL.cachesDirectory
        folder = place.appendingPathComponent("RuleStudioSpecs-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Writes `text` to the file at `path`, read from the project's folder, and gives its place on disk.
    @discardableResult
    func write(_ text: String, to path: String) throws -> URL {
        let file = project.appendingPathComponent(path).standardizedFileURL
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// The text of the file at `path`, read from the project's folder.
    func read(_ path: String) throws -> String {
        try String(contentsOf: project.appendingPathComponent(path).standardizedFileURL, encoding: .utf8)
    }

    func hasFolder(named name: String) -> Bool {
        FileManager.default.fileExists(atPath: folder(named: name).path)
    }

    /// Takes the folder from its place, keeping what is in it for ``moveBack(_:)``.
    func moveAway(_ name: String) throws {
        try FileManager.default.moveItem(at: folder(named: name), to: folder(named: "Away-\(name)"))
    }

    func moveBack(_ name: String) throws {
        try FileManager.default.moveItem(at: folder(named: "Away-\(name)"), to: folder(named: name))
    }
}
