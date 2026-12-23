//
//  Violation.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Foundation

/// Which violations a filter keeps by whether they are suppressed.
public enum SuppressionFilter: Sendable, Equatable {
    /// Suppressed and unsuppressed violations alike.
    case any
    /// Only violations the user has suppressed.
    case suppressedOnly
    /// Only violations that aren't suppressed.
    case unsuppressedOnly
}

/// Filter criteria for violations
public struct ViolationFilter: Sendable {
    public var ruleIDs: [String]?
    public var filePaths: [String]?
    public var severities: [Severity]?
    public var suppression: SuppressionFilter
    /// Whether to keep only violations that are still to be dealt with: see ``Violation/isOpen``.
    public var onlyOpen: Bool
    public var dateRange: ClosedRange<Date>?

    nonisolated public init(
        ruleIDs: [String]? = nil,
        filePaths: [String]? = nil,
        severities: [Severity]? = nil,
        suppression: SuppressionFilter = .any,
        onlyOpen: Bool = false,
        dateRange: ClosedRange<Date>? = nil
    ) {
        self.ruleIDs = ruleIDs
        self.filePaths = filePaths
        self.severities = severities
        self.suppression = suppression
        self.onlyOpen = onlyOpen
        self.dateRange = dateRange
    }

    nonisolated public static var all: Self {
        Self()
    }

    /// The violations of `ruleID` that Rule Detail counts as current: those that are still open, as on the
    /// Dashboard.
    nonisolated public static func current(of ruleID: String) -> Self {
        Self(ruleIDs: [ruleID], onlyOpen: true)
    }
}

/// Represents a SwiftLint rule violation
public struct Violation: Identifiable, Codable, Hashable, Sendable {
    nonisolated public let id: UUID
    nonisolated public let ruleID: String
    nonisolated public let filePath: String
    nonisolated public let line: Int
    nonisolated public let column: Int?
    nonisolated public let severity: Severity
    nonisolated public let message: String
    nonisolated public let detectedAt: Date
    nonisolated public var resolvedAt: Date?
    nonisolated public var suppressed: Bool
    nonisolated public var suppressionReason: String?
    /// Stands for the text of its line of code, by which the next analysis recognizes it: see ``ViolationSource``. Nil
    /// if the file couldn't be read. An export leaves it out.
    nonisolated public var lineFingerprint: String?

    nonisolated private enum CodingKeys: String, CodingKey {
        case id, ruleID, filePath, line, column, severity, message, detectedAt, resolvedAt, suppressed
        case suppressionReason
    }

    /// Whether it is still to be dealt with: neither suppressed nor resolved. The Dashboard, Rule Detail, the Dock
    /// badge and the notification after an analysis count these.
    nonisolated public var isOpen: Bool {
        !suppressed && resolvedAt == nil
    }

    nonisolated public init(
        ruleID: String,
        filePath: String,
        line: Int,
        severity: Severity,
        message: String,
        id: UUID = UUID(),
        column: Int? = nil,
        detectedAt: Date = Date.now,
        resolvedAt: Date? = nil,
        suppressed: Bool = false,
        suppressionReason: String? = nil
    ) {
        self.id = id
        self.ruleID = ruleID
        self.filePath = filePath
        self.line = line
        self.column = column
        self.severity = severity
        self.message = message
        self.detectedAt = detectedAt
        self.resolvedAt = resolvedAt
        self.suppressed = suppressed
        self.suppressionReason = suppressionReason
    }
}
