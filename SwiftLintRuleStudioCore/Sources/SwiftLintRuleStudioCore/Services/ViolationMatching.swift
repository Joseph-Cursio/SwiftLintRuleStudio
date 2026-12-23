//
//  ViolationMatching.swift
//  SwiftLintRuleStudio
//
//  Recognizes the violations of the last analysis in the next one, so that they keep the user's marks
//

import Foundation

/// Which violations of an analysis are the ones of the analysis before.
///
/// One is the same if it breaks the same rule in the same line of code of the same file. The line can have moved, and
/// the numbers in the message can change, such as a complexity. If the text of the line isn't known for both, as
/// for violations stored by an older version, the line number and the message have to be the same instead.
nonisolated enum ViolationMatching {
    /// Where a violation is, and what it says.
    struct Place {
        let ruleID: String
        let filePath: String
        let line: Int
        let column: Int?
        let message: String
        let lineFingerprint: String?

        func isBefore(_ other: Self) -> Bool {
            (line, column ?? 0) < (other.line, other.column ?? 0)
        }

        /// The message with no digits. Two violations of one rule can be in the same place and differ only in what they
        /// say, such as which rule a `swiftlint:disable` needn't name.
        var messageWithoutNumbers: String {
            message.filter { !$0.isNumber }
        }
    }

    /// What a violation passes on to the same one in the next analysis.
    struct State {
        let place: Place
        let detectedAt: Date
        let resolvedAt: Date?
        let suppressed: Bool
        let suppressionReason: String?

        var isMarked: Bool { suppressed || resolvedAt != nil }

        func hasSameMarks(as other: Self) -> Bool {
            suppressed == other.suppressed && (resolvedAt == nil) == (other.resolvedAt == nil)
        }

        func carried(onto violation: Violation) -> Violation {
            var carried = Violation(
                ruleID: violation.ruleID,
                filePath: violation.filePath,
                line: violation.line,
                severity: violation.severity,
                message: violation.message,
                id: violation.id,
                column: violation.column,
                detectedAt: detectedAt,
                resolvedAt: resolvedAt,
                suppressed: suppressed,
                suppressionReason: suppressionReason
            )
            // A line that couldn't be read this time is still the one it was.
            carried.lineFingerprint = violation.lineFingerprint ?? place.lineFingerprint
            return carried
        }
    }

    private struct LineOfCode: Hashable {
        let ruleID: String
        let filePath: String
        let fingerprint: String
        let messageWithoutNumbers: String
    }

    private struct LineNumber: Hashable {
        let ruleID: String
        let filePath: String
        let line: Int
        let message: String
    }

    /// A violation and the stored one that it is, by their indices.
    private struct Match {
        let violation: Int
        let state: Int
    }

    /// `violations`, each with the state of the stored one that it is. A violation with none is a new one, and stays as
    /// it is.
    static func carryingForward(onto violations: [Violation], from states: [State]) -> [Violation] {
        let places = violations.map(place)
        let statePlaces = states.map(\.place)
        var stateByViolation: [Int: Int] = [:]

        let statesByCode = group(statePlaces, by: lineOfCode)
        for (code, found) in group(places, by: lineOfCode) {
            guard let stored = statesByCode[code] else { continue }
            for match in matchesInEqualLines(found, in: places, with: stored, in: states) {
                stateByViolation[match.violation] = match.state
            }
        }

        let usedStates = Set(stateByViolation.values)
        let statesByNumber = group(statePlaces, by: lineNumber)
        for (number, inLine) in group(places, by: lineNumber) {
            let found = inLine.filter { stateByViolation[$0] == nil }
            let stored = (statesByNumber[number] ?? []).filter { !usedStates.contains($0) }
            // All of `found` are in one line, and so are all of `stored`. Where the text of both is
            // known, it has decided.
            guard let violation = found.first, let state = stored.first,
                  places[violation].lineFingerprint == nil || statePlaces[state].lineFingerprint == nil else {
                continue
            }
            for match in matchesInLine(found, in: places, with: stored, in: states) {
                stateByViolation[match.violation] = match.state
            }
        }

        return violations.indices.map { index in
            stateByViolation[index].map { states[$0].carried(onto: violations[index]) } ?? violations[index]
        }
    }

    /// The indices of the places that have one key, in the order they are in the file.
    private static func group<Key: Hashable>(_ places: [Place], by key: (Place) -> Key?) -> [Key: [Int]] {
        var groups: [Key: [Int]] = [:]
        for index in places.indices {
            if let group = key(places[index]) { groups[group, default: []].append(index) }
        }
        return groups.mapValues { $0.sorted { places[$0].isBefore(places[$1]) } }
    }

    private static func place(of violation: Violation) -> Place {
        Place(
            ruleID: violation.ruleID,
            filePath: violation.filePath,
            line: violation.line,
            column: violation.column,
            message: violation.message,
            lineFingerprint: violation.lineFingerprint
        )
    }

    private static func lineOfCode(_ place: Place) -> LineOfCode? {
        place.lineFingerprint.map {
            LineOfCode(
                ruleID: place.ruleID,
                filePath: place.filePath,
                fingerprint: $0,
                messageWithoutNumbers: place.messageWithoutNumbers
            )
        }
    }

    private static func lineNumber(_ place: Place) -> LineNumber? {
        LineNumber(ruleID: place.ruleID, filePath: place.filePath, line: place.line, message: place.message)
    }

    /// Matches violations in equal lines of a file with the stored ones.
    private static func matchesInEqualLines(
        _ found: [Int],
        in places: [Place],
        with stored: [Int],
        in states: [State]
    ) -> [Match] {
        let foundByLine = Dictionary(grouping: found) { places[$0].line }
        let storedByLine = Dictionary(grouping: stored) { states[$0].place.line }
        let alignment = LineAlignment(old: storedByLine.keys.sorted(), new: foundByLine.keys.sorted())
        return alignment.pairs.flatMap { pair in
            matchesInLine(foundByLine[pair.new] ?? [], in: places, with: storedByLine[pair.old] ?? [], in: states)
        } + matchesInOrder(
            alignment.restOfNew.flatMap { foundByLine[$0] ?? [] },
            in: places,
            with: alignment.restOfOld.flatMap { storedByLine[$0] ?? [] },
            in: states
        )
    }

    /// Matches violations in a line with the ones stored for it: in order if there are as many, and otherwise those in
    /// the same column first.
    private static func matchesInLine(
        _ found: [Int],
        in places: [Place],
        with stored: [Int],
        in states: [State]
    ) -> [Match] {
        guard found.count != stored.count else { return zip(found, stored).map(Match.init) }
        var storedByColumn = Dictionary(grouping: stored.reversed()) { states[$0].place.column }
        var matches: [Match] = []
        for violation in found {
            guard let state = storedByColumn[places[violation].column]?.popLast() else { continue }
            matches.append(Match(violation: violation, state: state))
        }
        let (matched, used) = (Set(matches.map(\.violation)), Set(matches.map(\.state)))
        return matches + matchesInOrder(
            found.filter { !matched.contains($0) },
            in: places,
            with: stored.filter { !used.contains($0) },
            in: states
        )
    }

    /// Matches violations in order with stored ones that nothing tells apart, or none if that could put a mark on the
    /// wrong one. It would hide a violation the user hasn't dealt with, so then all of them count as new.
    private static func matchesInOrder(
        _ found: [Int],
        in places: [Place],
        with stored: [Int],
        in states: [State]
    ) -> [Match] {
        guard let first = stored.first else { return [] }
        let haveSameMarks = stored.allSatisfy { states[$0].hasSameMarks(as: states[first]) }
        let isClear = haveSameMarks
            ? found.count <= stored.count || !states[first].isMarked
            : found.count == stored.count && haveMovedInOrder(
                from: stored.map { states[$0].place.line },
                to: found.map { places[$0].line }
            )
        return isClear ? zip(found, stored).map(Match.init) : []
    }

    /// Whether as many violations as before are likely the same ones in the same order.
    ///
    /// They aren't if one would go to the line of another. Then the edit may have removed one and added one elsewhere,
    /// unless the lines moved in groups of at least two on average, which isn't by chance.
    private static func haveMovedInOrder(from old: [Int], to new: [Int]) -> Bool {
        let oldLines = Set(old)
        guard zip(old, new).contains(where: { $0 != $1 && oldLines.contains($1) }) else { return true }

        // By line, since the violations in one always move together.
        let shifts = Dictionary(zip(old, new)) { first, _ in first }.sorted { $0.key < $1.key }.map { $1 - $0 }
        let groupCount = 1 + zip(shifts, shifts.dropFirst()).filter { $0 != $1 }.count
        return groupCount * 2 <= shifts.count
    }
}
