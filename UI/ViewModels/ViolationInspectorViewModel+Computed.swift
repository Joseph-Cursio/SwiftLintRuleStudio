//
//  ViolationInspectorViewModel+Computed.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import SwiftLintRuleStudioCore

extension ViolationInspectorViewModel {
    var violationCount: Int {
        filteredViolations.count
    }

    /// The workspace's violations that are neither suppressed nor resolved, whatever the filters show.
    var openViolationCount: Int {
        violations.filter(\.isOpen).count
    }

    /// The violations left to deal with, on the app's icon in the Dock.
    var dockBadgeLabel: String? {
        openViolationCount == 0 ? nil : "\(openViolationCount)"
    }

    /// What the notification after an analysis says.
    var analysisCompleteMessage: String {
        let count = openViolationCount
        guard !violations.isEmpty else { return "No violations found" }
        guard count > 0 else { return "No open violations" }
        let kind = count == violations.count ? "" : "open "
        let state = count == violations.count ? " found" : ""
        return "\(count) \(kind)violation\(count == 1 ? "" : "s")\(state)"
    }

    var selectedViolations: [Violation] {
        violations.filter { selectedViolationIds.contains($0.id) }
    }

    var errorCount: Int {
        filteredViolations.filter { $0.severity == .error }.count
    }

    var warningCount: Int {
        filteredViolations.filter { $0.severity == .warning }.count
    }

    var suppressedCount: Int {
        filteredViolations.filter(\.suppressed).count
    }

    var uniqueRules: [String] {
        Array(Set(violations.map(\.ruleID))).sorted()
    }

    var uniqueFiles: [String] {
        Array(Set(violations.map(\.filePath))).sorted()
    }
}
