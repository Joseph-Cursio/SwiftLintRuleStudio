import Foundation
import Gherkin

/// The time by the app's clock, as a feature writes it: `09:00:05`, always on one day.
nonisolated enum AppClock {
    /// The time of a scenario that doesn't say.
    static let start = day.addingTimeInterval(9 * 60 * 60)

    /// Midnight, UTC, of 1 January 2026.
    private static let day = Date(timeIntervalSince1970: 1_767_225_600)

    /// The time `text` writes.
    static func time(_ text: String) throws -> Date {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 3, let hours = parts[0], let minutes = parts[1], let seconds = parts[2],
              (0..<24).contains(hours), (0..<60).contains(minutes), (0..<60).contains(seconds) else {
            throw StepFailure("\"\(text)\" is no time of day, such as 09:00:05.")
        }
        return day.addingTimeInterval(TimeInterval((hours * 60 + minutes) * 60 + seconds))
    }

    /// `date` as a feature writes it.
    static func text(_ date: Date) -> String {
        let seconds = Int(date.timeIntervalSince(day))
        return [seconds / 3_600, seconds / 60 % 60, seconds % 60]
            .map { $0 < 10 ? "0\($0)" : "\($0)" }
            .joined(separator: ":")
    }
}
