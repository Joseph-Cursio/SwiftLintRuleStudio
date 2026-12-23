//
//  ConfigurationFileError.swift
//  SwiftLintRuleStudio
//
//  A failed lint whose backend knows which config file is to blame.
//

import Foundation

/// A lint that failed for one config file, from a backend that knows which. The `swiftlint` command
/// prints an error that names no file, so not every backend has one.
public protocol ConfigurationFileError: Error {
    /// The file, by the path the lint reached it at, which may go through a link. Nil when the error isn't
    /// about one file.
    var configurationFile: URL? { get }
}
