import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// Where a violation is, as a feature writes it: `Sources/A.swift:12`, or `Sources/A.swift:12:17` with its column.
nonisolated struct ViolationPlace: Equatable {
    /// From the project's folder, such as `../Shared/A.swift` for a file outside it.
    let file: String
    let line: Int
    let column: Int?

    /// The place `text` writes.
    init(_ text: String) throws {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        let numbers = parts.dropFirst().compactMap(Int.init)
        guard let path = parts.first, !path.isEmpty,
              (2...3).contains(parts.count), numbers.count == parts.count - 1 else {
            throw StepFailure("\"\(text)\" is no place in a file, such as Sources/A.swift:12 or Sources/A.swift:12:17.")
        }
        file = path
        line = numbers[0]
        column = numbers.count > 1 ? numbers[1] : nil
    }

    /// Where the app says `violation` is. It gives the whole path of a file outside the project, which a feature can't
    /// know, so that is written from the project's folder.
    init(_ violation: Violation, in files: ScenarioFiles) {
        let outside = files.project.deletingLastPathComponent().path + "/"
        file = violation.filePath.hasPrefix(outside)
            ? "../" + violation.filePath.dropFirst(outside.count)
            : violation.filePath
        line = violation.line
        column = violation.column
    }

    var text: String {
        ([file, String(line)] + (column.map { [String($0)] } ?? [])).joined(separator: ":")
    }

    /// Whether `other` is here. Without a column, this is the whole line.
    func holds(_ other: Self) -> Bool {
        file == other.file && line == other.line && (column == nil || column == other.column)
    }
}

/// One violation as `swiftlint lint --reporter json` reports it.
nonisolated struct ReportedViolation: Sendable {
    let rule: String
    /// Nil for the error about `warning_threshold`, which is about no file.
    let place: ViolationPlace?
    let severity: String
    let message: String
    /// The line of code it is in, if the feature gives it.
    let code: String?

    func json(in files: ScenarioFiles) -> [String: Any] {
        [
            "rule_id": rule,
            "file": place.map { files.project.appendingPathComponent($0.file).standardizedFileURL.path } ?? NSNull(),
            "line": place?.line ?? 0,
            "character": place?.column ?? NSNull(),
            "severity": severity.capitalized,
            "reason": message,
        ]
    }
}
