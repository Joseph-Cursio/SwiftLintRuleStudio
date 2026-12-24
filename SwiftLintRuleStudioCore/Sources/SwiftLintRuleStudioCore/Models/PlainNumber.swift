//
//  PlainNumber.swift
//  SwiftLintRuleStudio
//
//  Writing a decimal number to a configuration as people do.
//

import Yams

/// A decimal number that is saved as `100.0`. Yams writes a `Double` as `1e+2`.
nonisolated struct PlainNumber: ScalarRepresentable {
    let value: Double

    func represented() -> Node.Scalar {
        value.isFinite ? Node.Scalar(value.description, Tag(.float)) : value.represented()
    }

    /// `value` with every `Double` in it, at any level, as a ``PlainNumber``.
    static func replacingDecimals(in value: Any) -> Any {
        switch value {
        case let number as Double:
            Self(value: number)

        case let list as [Any]:
            list.map(replacingDecimals)

        case let block as [String: Any]:
            block.mapValues(replacingDecimals)

        default:
            value
        }
    }
}
