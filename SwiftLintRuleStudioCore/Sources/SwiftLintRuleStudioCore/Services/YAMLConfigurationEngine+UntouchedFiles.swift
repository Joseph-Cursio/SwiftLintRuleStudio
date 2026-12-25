//
//  YAMLConfigurationEngine+UntouchedFiles.swift
//  SwiftLintRuleStudio
//
//  Reading what a save would change, so that it doesn't.
//

import Foundation
import Yams

extension YAMLConfigurationEngine {
    /// The top-level keys that hold a bare `True` or `FALSE`. SwiftLint takes no bare switch for a
    /// rule, so these ride through untouched. In lower case the app has always read one.
    static func capitalizedSwitchKeys(in node: Node) -> Set<String> {
        let switches = passthroughNodes(from: node, modeledKeys: []).filter { _, value in
            guard let scalar = value.scalar, parseScalarValue(scalar) is Bool else { return false }
            return scalar.string != scalar.string.lowercased()
        }
        return Set(switches.keys)
    }
}
