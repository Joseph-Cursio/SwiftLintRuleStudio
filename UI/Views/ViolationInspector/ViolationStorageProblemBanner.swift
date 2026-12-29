//
//  ViolationStorageProblemBanner.swift
//  SwiftLintRuleStudio
//
//  Warns when the app can't use its violations database, so that marks on violations aren't kept.
//

import AppKit
import SwiftLintRuleStudioCore
import SwiftUI

/// Shown above every section: the Dashboard and Rule Detail count violations as well, and none of them knows of the
/// marks in the file.
struct ViolationStorageProblemBanner: View {
    let problem: ViolationStorageProblem
    var showInFinder: (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.octagon.fill")
                .foregroundStyle(.red)
                .font(.title2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("The app can't use its violations database")
                    .font(.headline)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            if problem.fileExists {
                Button("Show in Finder") { showInFinder(problem.databasePath) }
                    .help(path)
                    .accessibilityIdentifier("ViolationStorageProblemShowInFinderButton")
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.red.opacity(0.1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.red.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ViolationStorageProblemBanner")
    }

    private var message: String {
        "The reason given is: \(problem.reason). Violations you marked before don't show their marks, and marks you "
            + "add now are lost when you quit. "
            + (problem.fileExists
                ? "The app hasn't changed the file. If it is only locked or read-only, fix that and reopen the app. "
                    + "If it is damaged, quit the app, move the file to another folder and reopen, which starts a new "
                    + "database without the earlier marks."
                : "The app couldn't make the file \(path). Check that its folder exists and that you can write to it, "
                    + "then reopen the app.")
    }

    private var path: String { problem.databasePath.path(percentEncoded: false) }
}

#Preview {
    ViolationStorageProblemBanner(problem: ViolationStorageProblem(
        databasePath: URL(fileURLWithPath: "/tmp/violations.db"),
        reason: "file is not a database"
    ))
    .padding()
}
