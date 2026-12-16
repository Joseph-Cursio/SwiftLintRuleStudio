//
//  ExportReportView.swift
//  SwiftLintRuleStudio
//
//  View for exporting violation reports in HTML, JSON, or CSV format
//

import SwiftLintRuleStudioCore
import SwiftUI

struct ExportReportView: View {
    @Environment(\.appCapabilities) private var capabilities: Set<AppCapability>
    @State private var model = ExportReportModel()

    var body: some View {
        ExportReportContent(
            model: model,
            savesToTypedPath: capabilities.contains(.saveToTypedPath)
        )
    }
}
