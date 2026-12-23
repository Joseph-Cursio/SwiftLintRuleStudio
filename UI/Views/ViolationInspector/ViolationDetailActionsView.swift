//
//  ViolationDetailActionsView.swift
//  SwiftLintRuleStudio
//

import SwiftLintRuleStudioCore
import SwiftUI

struct ViolationDetailActionsView: View {
    let violation: Violation
    @Binding var showSuppressDialog: Bool
    let canSuppress: Bool
    let onUnsuppress: () -> Void
    let onResolve: () -> Void
    let onReopen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Actions")
                .font(.headline)

            HStack(spacing: 12) {
                suppressionButton
                resolutionButton
            }
        }
    }

    @ViewBuilder private var suppressionButton: some View {
        if canSuppress, !violation.suppressed {
            // A single store into a `@Binding` the parent owns and a test supplies, so
            // the effect is already reachable; naming it would produce a method whose
            // whole content is the store. `Unreachable Effect Closure` reports it because
            // a bare assignment is not a member setter — the one shape where its
            // single-store gate cannot see that the seam already exists.
            // swiftprojectlint:disable:next unreachable-effect-closure
            Button {
                showSuppressDialog = true
            } label: {
                Label("Suppress", systemImage: "eye.slash")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("ViolationDetailSuppressButton")
        } else if canSuppress {
            Button(action: onUnsuppress) {
                Label("Unsuppress", systemImage: "eye")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("ViolationDetailUnsuppressButton")
        }
    }

    @ViewBuilder private var resolutionButton: some View {
        if violation.resolvedAt == nil {
            Button(action: onResolve) {
                Label("Mark as Resolved", systemImage: "checkmark.circle")
            }
            .buttonStyle(.borderedProminent)
        } else {
            Button(action: onReopen) {
                Label("Reopen", systemImage: "arrow.uturn.backward.circle")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("ViolationDetailReopenButton")
        }
    }
}
