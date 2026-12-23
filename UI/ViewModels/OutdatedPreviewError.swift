//
//  OutdatedPreviewError.swift
//  SwiftLintRuleStudio
//
//  A previewed change that wasn't saved, since the file was edited under it
//

import Foundation
import SwiftLintRuleStudioCore

/// The configuration was edited after the change to it was previewed, so saving would write something nobody
/// has reviewed. The preview shows the change to the file as it is now.
struct OutdatedPreviewError: LocalizedError {
    var errorDescription: String? {
        "The configuration was changed after this preview opened, so nothing has been saved yet. "
            + "The preview now shows your change to the file as it is. Review it, then save."
    }
}

extension YAMLConfigurationEngine.ConfigDiff {
    /// Whether someone who has reviewed `other` has reviewed this. What neither shows, such as a comment inside a
    /// list, can differ: a save keeps what the file has.
    func showsTheSame(as other: Self) -> Bool {
        before == other.before && after == other.after && changes == other.changes
    }
}
