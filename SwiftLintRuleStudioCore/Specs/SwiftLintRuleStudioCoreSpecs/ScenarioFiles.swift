import Foundation

/// The files of one scenario, in a temporary folder of their own that goes when the scenario does: the project the
/// app has open, and whatever the app keeps outside it.
nonisolated final class ScenarioFiles: Sendable {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("RuleStudioSpecs-\(UUID().uuidString)", isDirectory: true)

    /// The folder of the project the app has open.
    var project: URL { folder.appendingPathComponent("Project", isDirectory: true) }

    /// The project's own .swiftlint.yml.
    var config: URL { project.appendingPathComponent(".swiftlint.yml") }

    /// Where the app keeps its backups, outside the project.
    var backups: URL { folder.appendingPathComponent("Backups", isDirectory: true) }

    /// Where the app keeps the violations.
    var violations: URL { folder.appendingPathComponent("violations.db") }

    /// The project starts as an empty folder. If it can't be made, the first file written to it fails.
    init() {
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
}
