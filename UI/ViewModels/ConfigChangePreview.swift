//
//  ConfigChangePreview.swift
//  SwiftLintRuleStudio
//
//  A change to the configuration that is reviewed before it is saved
//

import Foundation
import Observation
import SwiftLintRuleStudioCore

/// A change to a configuration as the file is now, not saved yet.
struct PreparedConfigChange {
    let diff: YAMLConfigurationEngine.ConfigDiff
    /// What the diff can't show by itself, such as the rules the change leaves out.
    var note: String?
    /// Whether there is anything to save. By the time the user saves, another app can have made the same change.
    let isNeeded: Bool
    /// What the screen does when the file has the change already, such as no longer offering it.
    var whenNotNeeded: () -> Void = {}
    /// Writes the change, and tells the rest of the app.
    let write: () throws -> Void
}

/// Shows a change before it is saved, for Rule Detail, Rule Audit, Version Check and Version History.
///
/// It holds how to make the change, not the configuration it led to: the file can be edited in another app while the
/// preview is up, so a save makes the change again, to the file as it is then.
@MainActor
@Observable
final class ConfigChangePreview {
    /// The change under review: set by `show(_:)`, cleared by `save()` and `cancel()`.
    var diff: YAMLConfigurationEngine.ConfigDiff?
    /// What the preview says beside `diff`.
    private(set) var note: String?
    /// Whether the change under review is one to save, and not what the file has already.
    private(set) var isNeeded = false

    /// What the change is to, for the question about unsaved changes.
    let name: String
    @ObservationIgnored private var prepare: (() throws -> PreparedConfigChange)?

    init(name: String) {
        self.name = name
    }

    /// Puts the change that `prepare` makes under review. Nothing is written. Throws when it can't be made.
    func show(_ prepare: @escaping () throws -> PreparedConfigChange) throws {
        let change = try prepare()
        if !change.isNeeded { change.whenNotNeeded() }
        show(change, note: nil)
        self.prepare = prepare
    }

    /// Writes the change under review and closes the preview. A change that can't be written stays under review.
    ///
    /// If the file was edited in another app since, so that the change isn't what was reviewed, the change to the
    /// file as it is now is put under review instead, and ``OutdatedPreviewError`` thrown.
    func save() throws {
        guard let reviewed = diff, let prepare else { return }
        let change = try prepare()
        if change.isNeeded {
            guard change.diff.showsTheSame(as: reviewed) else {
                let outdated = OutdatedPreviewError()
                show(change, note: outdated.localizedDescription)
                throw outdated
            }
            try change.write()
        } else {
            change.whenNotNeeded()
        }
        cancel()
    }

    func cancel() {
        diff = nil
        note = nil
        isNeeded = false
        prepare = nil
    }

    private func show(_ change: PreparedConfigChange, note: String?) {
        let notes = [note, change.note].compactMap(\.self)
        self.note = notes.isEmpty ? nil : notes.joined(separator: "\n\n")
        isNeeded = change.isNeeded
        diff = change.diff
    }
}
