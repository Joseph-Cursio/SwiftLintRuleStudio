//
//  UITestConfigFetcher.swift
//  SwiftLintRuleStudio
//
//  Gives Import Config a configuration without the network, for a UI test.
//

import Foundation
import SwiftLintRuleStudioCore

/// Answers every URL with the YAML a UI test passed to the app.
struct UITestConfigFetcher: URLConfigFetcherProtocol {
    let yaml: String

    /// Nil unless the app runs under `-uiTesting` with `UI_TEST_IMPORT_YML`, so a normal launch
    /// always fetches for real.
    static var requested: Self? {
        guard TestGuard.isUITesting else { return nil }
        return ProcessInfo.processInfo.environment["UI_TEST_IMPORT_YML"].map(Self.init)
    }

    func fetchConfig(from _: URL) -> String { yaml }

    func validateURL(_: URL) -> URLValidationResult { .valid }
}
