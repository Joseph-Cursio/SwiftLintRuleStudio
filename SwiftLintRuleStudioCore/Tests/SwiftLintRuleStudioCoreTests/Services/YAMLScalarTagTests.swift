//
//  YAMLScalarTagTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  How a scalar's YAML tag and style decide its parsed type. An explicit core
//  tag decides. Without one, only a plain scalar is resolved implicitly, and a
//  quoted scalar is a string.
//
//  The value used to override the YAML in three ways:
//  - `!hint "5"` was read as the number 5, because the tag checks were
//    `tag.contains("int") || …` and matched any local tag containing the word;
//  - a quoted `"true"` was read as a Bool, because the bool check fell back to
//    the value whatever the tag;
//  - `!!str 5` was read as the number 5, because the plain-scalar fallback
//    ignored the explicit tag.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing
import Yams

struct YAMLScalarTagTests {

    private static func parsed(_ yaml: String) throws -> [String: Any] {
        let node = try Yams.compose(yaml: yaml)
        return try YAMLConfigurationEngine.nodeToDictionary(try #require(node))
    }

    @Test("an explicit core tag decides the type, whatever the style")
    func coreTagsDecide() throws {
        let values = try Self.parsed("""
            counted: !!int "5"
            scaled: !!float "2.5"
            flag: !!bool "true"
            named: !!str 5
            word: !!str true
            """)
        #expect(values["counted"] as? Int == 5)
        #expect(values["scaled"] as? Double == 2.5)
        #expect(values["flag"] as? Bool == true)
        #expect(values["named"] as? String == "5")
        #expect(values["word"] as? String == "true")
    }

    @Test("a quoted scalar is a string, however it reads")
    func quotedIsString() throws {
        let values = try Self.parsed("""
            double: "true"
            single: 'false'
            number: "120"
            ratio: '0.5'
            """)
        #expect(values["double"] as? String == "true")
        #expect(values["single"] as? String == "false")
        #expect(values["number"] as? String == "120")
        #expect(values["ratio"] as? String == "0.5")
    }

    @Test("anything with a tag of its own is a string, as SwiftLint takes it")
    func localTags() throws {
        let values = try Self.parsed("""
            plain: !hint 5
            quoted: !hint "5"
            word: !point x
            flag: !hint True
            day: ! 2020-01-01
            """)
        #expect(values["plain"] as? String == "5")
        #expect(values["flag"] as? String == "True")
        #expect(values["day"] as? String == "2020-01-01")
        #expect(values["quoted"] as? String == "5")
        #expect(values["word"] as? String == "x")
    }

    @Test("a plain untagged scalar resolves implicitly: bool, then integer, then float")
    func plainScalars() throws {
        let values = try Self.parsed("""
            limit: 120
            ratio: 0.5
            on: true
            off: false
            name: xcode
            """)
        #expect(values["limit"] as? Int == 120)
        #expect(values["ratio"] as? Double == 0.5)
        #expect(values["on"] as? Bool == true)
        #expect(values["off"] as? Bool == false)
        #expect(values["name"] as? String == "xcode")
    }

    @Test("a null and an unquoted date aren't text, and true and false count in any case")
    func nullsDatesAndSwitches() throws {
        let values = try Self.parsed("""
            tilde: ~
            nothing:
            word: null
            day: 2020-01-01
            time: 2001-12-14 21:59:43
            capital: True
            shouted: FALSE
            """)
        #expect(values["tilde"] as? YAMLNullOrDate == .null)
        #expect(values["nothing"] as? YAMLNullOrDate == .null)
        #expect(values["word"] as? YAMLNullOrDate == .null)
        #expect(values["day"] as? YAMLNullOrDate == .date("2020-01-01"))
        #expect(values["time"] as? YAMLNullOrDate == .date("2001-12-14 21:59:43"))
        #expect(values["capital"] as? Bool == true)
        #expect(values["shouted"] as? Bool == false)
    }

    /// YAML has a type for some of these, but SwiftLint can't make a value of it, so takes the text.
    @Test("what SwiftLint takes as text is text",
          arguments: ["yes", "Off", "0x10", "1_000", "1:30", ".inf", "nan", "2020-1-1", "'2020-01-01'", "'~'", "''"])
    func staysText(written: String) throws {
        let value = try Self.parsed("key: \(written)")["key"]
        #expect(value as? String == written.trimmingCharacters(in: ["'"]))
    }

    /// A string that reads like a bool or a number must come back a string. The serializer quotes
    /// it, and that holds only if the parser honours the quotes.
    @Test("parsing, saving and parsing again keeps each value's type")
    @MainActor
    func roundTripKeepsTypes() throws {
        let yaml = """
            line_length:
              ignores_comments: "true"
              label: !!str 5
              plain_flag: true
              capital_flag: True
              since: 2020-01-01
              error: ~
              warning: 120
            """
        let once = try YAMLConfigurationEngine.parse(yaml)
        let twice = try YAMLConfigurationEngine.parse(try YAMLConfigurationEngine.serialize(once))
        let parameters = try #require(twice.rules["line_length"]?.parameters)
        #expect(parameters["ignores_comments"]?.value as? String == "true")
        #expect(parameters["label"]?.value as? String == "5")
        #expect(parameters["plain_flag"]?.value as? Bool == true)
        #expect(parameters["capital_flag"]?.value as? Bool == true)
        #expect(parameters["since"]?.value as? YAMLNullOrDate == .date("2020-01-01"))
        #expect(parameters["error"]?.value as? YAMLNullOrDate == .null)
        #expect(parameters["warning"]?.value as? Int == 120)
    }
}
