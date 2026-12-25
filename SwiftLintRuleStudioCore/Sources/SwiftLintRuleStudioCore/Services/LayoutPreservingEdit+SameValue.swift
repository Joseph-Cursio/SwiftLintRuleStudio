//
//  LayoutPreservingEdit+SameValue.swift
//  SwiftLintRuleStudio
//
//  Comparing the values two pieces of YAML hold.
//

extension LayoutPreservingEdit {
    /// Equality that keeps types apart: `true`, `1` and `1.0` are three different values to
    /// SwiftLint, which rejects a setting of the wrong type.
    static func sameValue(_ lhs: Any?, _ rhs: Any?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil):
            return true

        case let (lhs as Bool, rhs as Bool):
            return lhs == rhs

        case let (lhs as Int, rhs as Int):
            return lhs == rhs

        case let (lhs as Double, rhs as Double):
            return lhs == rhs

        case let (lhs as String, rhs as String):
            return lhs == rhs

        case let (lhs as YAMLNullOrDate, rhs as YAMLNullOrDate):
            return lhs == rhs

        case let (lhs as YAMLTaggedValue, rhs as YAMLTaggedValue):
            return lhs == rhs

        case let (lhs as [Any], rhs as [Any]):
            return lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { sameValue($0, $1) }

        case let (lhs as [String: Any], rhs as [String: Any]):
            return lhs.count == rhs.count && lhs.allSatisfy { key, value in
                rhs[key].map { sameValue(value, $0) } ?? false
            }

        default:
            return false
        }
    }
}
