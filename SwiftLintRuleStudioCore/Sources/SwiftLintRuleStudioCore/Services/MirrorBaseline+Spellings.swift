//
//  MirrorBaseline+Spellings.swift
//  SwiftLintRuleStudio
//
//  Which keys of a baseline SwiftLint uses for a file it has two paths for.
//

import Foundation

nonisolated extension MirrorBaseline {
    /// Where the keys of a baseline go in the mirror.
    struct Moves {
        let places: [Place]
        /// The files SwiftLint lints in the workspace, by the paths it has for them; nil when that isn't known.
        var lintedFiles: Set<String>?
        /// The rules whose violations count.
        var ruleIds: Set<String> = []

        /// The keys `key` may have in the mirror; see ``MirrorBaseline/move(_:to:)``.
        ///
        /// SwiftLint has two paths for a file in `/tmp`, `/var` or `/etc`, and a key with the one it doesn't use
        /// covers nothing. Where the copy has just one, it would, so that key stays as it is.
        func keys(for key: String) -> [String]? {
            guard let keys = MirrorBaseline.move(key, to: places) else { return nil }
            guard losesSpelling(key) else { return keys }
            return lintedFiles?.contains(MirrorBaseline.path(of: key)) == true ? keys : [key]
        }

        /// Stops the simulation where `entries` cover other violations by one path SwiftLint lints a file by than by
        /// the other, and where it isn't known which it uses.
        func check(_ entries: [[String: Any]], from baseline: URL) throws {
            var covered: [String: [Data: Int]] = [:]
            for entry in entries {
                guard let violation = entry["violation"] as? [String: Any],
                      let rule = violation["ruleIdentifier"] as? String, ruleIds.contains(rule),
                      let key = MirrorBaseline.key(of: entry), losesSpelling(key),
                      MirrorBaseline.move(key, to: places) != nil else { continue }
                guard lintedFiles != nil else { throw refusal(baseline, file: MirrorBaseline.path(of: key)) }
                let content = try JSONSerialization.data(
                    withJSONObject: MirrorBaseline.setting("", as: entry),
                    options: .sortedKeys
                )
                covered[MirrorBaseline.path(of: key), default: [:]][content, default: 0] += 1
            }
            for path in covered.keys {
                let plain = MirrorPaths.unprivate(path)
                let spellings = [plain, "/private" + plain]
                guard spellings.allSatisfy({ lintedFiles?.contains($0) == true }) else { continue }
                guard covered[spellings[0]] == covered[spellings[1]] else { throw refusal(baseline, file: plain) }
            }
        }

        /// Whether `key` names a file by one of two paths, and the mirror is where its copy has one.
        private func losesSpelling(_ key: String) -> Bool {
            // A relative key can look like a whole path in `/`, so one of the folders there has to hold it.
            places.contains { $0.hasTwoSpellings && $0.rest(of: MirrorBaseline.path(of: key)) != nil }
                && !places.compactMap(\.mirror).contains(where: MirrorPaths.hasTwoSpellings)
        }

        private func refusal(_ baseline: URL, file: String) -> MirrorUnsupportedSetupError {
            MirrorUnsupportedSetupError(
                reason: "\(baseline.lastPathComponent) has violations of \(file). SwiftLint has two paths for that "
                    + "file, with /private and without, and the baseline may cover it by one of them only."
            )
        }
    }
}
