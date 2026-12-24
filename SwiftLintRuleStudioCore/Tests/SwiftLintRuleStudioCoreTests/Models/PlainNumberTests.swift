//
//  PlainNumberTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Decimal numbers in a rule's settings, as they are saved.
//

@testable import SwiftLintRuleStudioCore
import Testing

struct PlainNumberTests {
    @Test("Decimal numbers are written as people write them", arguments: [
        (0.0, "0.0"), (100.0, "100.0"), (60.5, "60.5"), (-0.001, "-0.001"), (1e20, "1e+20"),
    ])
    func writesPlainNumbers(number: Double, text: String) throws {
        var config = YAMLConfigurationEngine.YAMLConfig()
        let nested: [Any] = [number, ["min": number]]
        config.rules["some_rule"] = RuleConfiguration(enabled: true, parameters: ["items": AnyCodable(nested)])
        let yaml = try YAMLConfigurationEngine.serialize(config)
        #expect(yaml.contains("- \(text)\n"))
        #expect(yaml.contains("min: \(text)\n"))
        let read = try YAMLConfigurationEngine.parse(yaml).rules["some_rule"]?.parameters?["items"]?.value
        #expect(LayoutPreservingEdit.sameValue(read, nested))
    }
}
