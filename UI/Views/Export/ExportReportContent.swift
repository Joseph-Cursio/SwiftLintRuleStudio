//
//  ExportReportContent.swift
//  SwiftLintRuleStudio
//

import SwiftLintRuleStudioCore
import SwiftUI

/// The export form: format, contents, output path (Studio only) and the export action, drawn from and
/// writing to the model `ExportReportView` owns.
struct ExportReportContent: View {
    @Environment(\.dependencies) var dependencies: DependencyContainer
    @Bindable var model: ExportReportModel

    /// Whether the form has a path to save to. Without one, Export asks in a save window, which
    /// is the only way the sandboxed edition may write outside its container.
    let savesToTypedPath: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                formatSection
                contentSection
                if savesToTypedPath {
                    outputSection
                }
                actionSection
            }
            .padding(24)
        }
        .navigationTitle("Export Report")
        .onAppear {
            setDefaultOutputPath()
            loadViolations()
        }
        // An analysis started in Violations may finish while this is on screen.
        .onReceive(dependencies.workspaceAnalyzer.analysisFinishedPublisher, perform: loadViolations)
        .alert("Export Error", isPresented: $model.showError) {
            Button("OK") { }
        } message: {
            Text(model.errorMessage)
        }
    }
}
