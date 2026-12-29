//
//  SuppressViolationDialog.swift
//  SwiftLintRuleStudio
//
//  Sheet for capturing a suppression reason before suppressing a violation
//

import SwiftUI

struct SuppressViolationDialog: View {
    @Binding var reason: String
    let onSuppress: (String) -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                SwiftUI.Section {
                    TextField("Reason (optional)", text: $reason, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    Text("Suppression Reason")
                } footer: {
                    Text("This is a temporary mark to help you work through the analysis. The app keeps it until you" +
                         " click Unsuppress. Your code doesn't change, and SwiftLint still reports the violation.")
                }
            }
            .navigationTitle("Suppress Violation")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Suppress") {
                        onSuppress(reason.isEmpty ? "Suppressed via Violation Inspector" : reason)
                    }
                }
            }
        }
        .frame(width: 500, height: 300)
    }
}

#Preview {
    @Previewable @State var reason = ""
    SuppressViolationDialog(
        reason: $reason,
        onSuppress: { _ in },
        onCancel: {}
    )
}
