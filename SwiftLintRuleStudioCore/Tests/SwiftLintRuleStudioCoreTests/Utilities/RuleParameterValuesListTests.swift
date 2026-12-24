//
//  RuleParameterValuesListTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Adding an entry to a rule's list option, and taking one out.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct RuleParameterValuesListTests {
    private static func option(_ defaults: [Any], name: String = "items") -> RuleParameter {
        RuleParameter(name: name, type: .array, defaultValue: AnyCodable(defaults))
    }

    private static let numberList = option([0.0, 1.0, 100.0])
    private static let nestedList = option([["case"], ["type_alias", "associated_type"]])
    private static let textList = option(["QuickSpec"])
    private static let empty = option([])
    private static let rangeList = option([], name: "exclude_ranges")

    private static func stored(_ entries: Any) -> RuleParameterValues {
        RuleParameterValues(values: ["items": AnyCodable(entries)])
    }

    /// The list a save writes, with the types of its entries.
    private func isStored(_ values: RuleParameterValues, _ expected: [Any]) -> Bool {
        LayoutPreservingEdit.sameValue(values.values["items"]?.value, expected)
    }

    @Test("The defaults tell what the entries are, and without any they are texts, lists or blocks")
    func entryKind() {
        let none = RuleParameterValues()
        #expect(none.entryKind(for: Self.numberList) == .number)
        #expect(none.entryKind(for: Self.nestedList) == .list)
        #expect(none.entryKind(for: Self.textList) == .text)
        #expect(none.entryKind(for: Self.empty) == .text)
        #expect(none.entryKind(for: Self.rangeList) == .block)
        #expect(none.entryKind(for: Self.option([], name: "allowed_transitive_imports")) == .block)

        #expect(Self.stored(["60"]).entryKind(for: Self.numberList) == .number)
        #expect(Self.stored(["case"]).entryKind(for: Self.nestedList) == .list)
        #expect(Self.stored([5]).entryKind(for: Self.textList) == .text)
        #expect(Self.stored([5, 0.5]).entryKind(for: Self.empty) == .text)
        #expect(Self.stored([["case"]]).entryKind(for: Self.empty) == .list)
        #expect(Self.stored([["min": 1.0]]).entryKind(for: Self.empty) == .block)
        #expect(Self.stored([true]).entryKind(for: Self.empty) == .text)
    }

    @Test("A number is added as a number, and the others stay as they are")
    func addNumber() {
        var values = RuleParameterValues()
        values.addEntry(" 60 ", to: Self.numberList)
        #expect(isStored(values, [0.0, 1.0, 100.0, 60]))
        values.addEntry("-0.5", to: Self.numberList)
        #expect(isStored(values, [0.0, 1.0, 100.0, 60, -0.5]))
        #expect(values.arrayValue(for: Self.numberList) == ["0.0", "1.0", "100.0", "60", "-0.5"])
    }

    @Test("What isn't a number can't be added to numbers", arguments: ["", " ", "sixty", "1,5", "inf", "nan", "[60]"])
    func rejectsForNumbers(text: String) {
        var values = RuleParameterValues()
        #expect(!values.canAddEntry(text, to: Self.numberList))
        values.addEntry(text, to: Self.numberList)
        #expect(values.values.isEmpty)
    }

    @Test("Texts are trimmed, stay texts, and can't be empty")
    func addText() {
        var values = RuleParameterValues()
        #expect(!values.canAddEntry("", to: Self.empty))
        #expect(!values.canAddEntry(" \t ", to: Self.empty))
        values.addEntry("  2060\t", to: Self.empty)
        values.addEntry("with spaces, and [brackets]", to: Self.empty)
        #expect(isStored(values, ["2060", "with spaces, and [brackets]"]))
    }

    @Test("A list is added to lists, however it is typed", arguments: [
        "ib_action, subtype", "[ib_action, subtype]", "[\"ib_action\", \"subtype\"]", " ib_action,subtype, ",
    ])
    func addList(text: String) {
        var values = RuleParameterValues()
        values.addEntry(text, to: Self.nestedList)
        #expect(isStored(values, [["case"], ["type_alias", "associated_type"], ["ib_action", "subtype"]]))
        #expect(values.arrayValue(for: Self.nestedList).last == "[ib_action, subtype]")
        #expect(!values.canAddEntry("[]", to: Self.nestedList))
        #expect(!values.canAddEntry(" , ", to: Self.nestedList))
    }

    @Test("An entry is taken out by its place, and the others stay as they are")
    func removeEntry() {
        var values = Self.stored(["case", ["subtype"], "case"])
        values.removeEntry(at: 2, from: Self.nestedList)
        #expect(isStored(values, ["case", ["subtype"]]))
        values.removeEntry(at: 2, from: Self.nestedList)
        #expect(isStored(values, ["case", ["subtype"]]))

        var numbers = RuleParameterValues()
        numbers.removeEntry(at: 1, from: Self.numberList)
        #expect(isStored(numbers, [0.0, 100.0]))
    }

    @Test("Blocks can be taken out but not added")
    func blocks() {
        let ranges = [["min": 1.0, "max": 5.0], ["min": 7.0]]
        var values = RuleParameterValues(values: ["exclude_ranges": AnyCodable(ranges)])
        #expect(!values.canAddEntry("1", to: Self.rangeList))
        #expect(values.arrayValue(for: Self.rangeList) == ["{max: 5.0, min: 1.0}", "{min: 7.0}"])
        values.removeEntry(at: 0, from: Self.rangeList)
        #expect(values.arrayValue(for: Self.rangeList) == ["{min: 7.0}"])
    }

    @Test("A change repairs the texts the app used to write for numbers and lists")
    func repairs() {
        var numbers = Self.stored(["0.0", "60", "sixty", 7])
        numbers.addEntry("90", to: Self.numberList)
        #expect(isStored(numbers, [0.0, 60, "sixty", 7, 90]))

        var lists = Self.stored(["[\"case\"]", "[\"ib_action\", \"subtype\"]", "initializer"])
        lists.removeEntry(at: 0, from: Self.nestedList)
        #expect(isStored(lists, [["ib_action", "subtype"], "initializer"]))

        var texts = Self.stored(["[60]", "60"])
        texts.addEntry("90", to: Self.textList)
        #expect(isStored(texts, ["[60]", "60", "90"]))
    }

    @Test("A change repairs the texts the app used to write for blocks")
    func repairsBlocks() throws {
        let texts = ["[\"max\": 5.0, \"min\": 1.0]", "[\"min\": 7.5, \"max\": 8.5]", "[1, 2]", "seven"]
        var values = RuleParameterValues(values: ["exclude_ranges": AnyCodable(texts)])
        values.removeEntry(at: 0, from: Self.rangeList)
        let ranges = values.values["exclude_ranges"]?.value
        #expect(LayoutPreservingEdit.sameValue(ranges, [["min": 7.5, "max": 8.5], "[1, 2]", "seven"] as [Any]))

        let imports = Self.option([], name: "allowed_transitive_imports")
        let written = ["one", "[\"module\": \"Foundation\", \"allowed_transitive_imports\": [\"Dispatch\"]]"]
        values.values[imports.name] = AnyCodable(written)
        values.removeEntry(at: 0, from: imports)
        let block: [String: Any] = ["module": "Foundation", "allowed_transitive_imports": ["Dispatch"]]
        #expect(LayoutPreservingEdit.sameValue(values.values[imports.name]?.value, [block]))
    }

    @Test("A change writes the numbers and switches in a list of texts as texts", arguments: [[], ["QuickSpec"]])
    func repairsTexts(defaults: [String]) {
        let list = Self.option(defaults)
        var values = Self.stored([2_060, "00AD", 0.5, true])
        #expect(values.canAddEntry("200E", to: list))
        values.addEntry("200E", to: list)
        #expect(isStored(values, ["2060", "00AD", "0.5", "true", "200E"]))

        var numbers = Self.stored([2_060, 2_061])
        numbers.removeEntry(at: 0, from: list)
        #expect(isStored(numbers, ["2061"]))
    }

    @Test("A single value is a list of one, and nothing at all is the default")
    func singleValue() {
        var values = Self.stored(60)
        #expect(values.arrayValue(for: Self.numberList) == ["60"])
        values.addEntry("90", to: Self.numberList)
        #expect(isStored(values, [60, 90]))
        #expect(Self.stored(YAMLNullOrDate.null).arrayValue(for: Self.numberList) == ["0.0", "1.0", "100.0"])
    }

    // MARK: - Lists under warning and error

    private static let accessLevels = option(["open", "public"], name: "warning")

    /// What a save writes under `warning`, for a rule with `settings` in the file.
    private static func savedWarnings(_ settings: [String: AnyCodable]) -> [String]? {
        RuleParameterValues(readFrom: RuleConfiguration(parameters: settings))
            .overrides(of: [accessLevels])["warning"]?.value as? [String]
    }

    @Test("Beside a list under error, one under warning is saved even when it is the default")
    func keepsDefaultWarnings() {
        let levels = AnyCodable(["open", "public"])
        #expect(Self.savedWarnings(["warning": levels, "error": AnyCodable(["package"])]) == ["open", "public"])
        #expect(Self.savedWarnings(["warning": levels, "error": AnyCodable("package")]) == ["open", "public"])
        #expect(Self.savedWarnings(["warning": levels, "error": AnyCodable([String]())]) == nil)
        #expect(Self.savedWarnings(["warning": levels]) == nil)
    }

    @Test("Without a list under warning, one under error leaves the rule none, and a save adds none")
    func readsNoWarnings() {
        for settings in [["error": AnyCodable(["package"])], ["error": AnyCodable("package")]] {
            let values = RuleParameterValues(readFrom: RuleConfiguration(parameters: settings))
            #expect(values.arrayValue(for: Self.accessLevels).isEmpty)
            #expect(values.overrides(of: [Self.accessLevels]) == settings)
            #expect(values.overrides(of: nil) == settings)
        }
    }

    @Test("An empty list under warning alone is the default")
    func readsEmptyWarnings() {
        let settings = RuleConfiguration(parameters: ["warning": AnyCodable([String]())])
        #expect(RuleParameterValues(readFrom: settings).arrayValue(for: Self.accessLevels) == ["open", "public"])
    }

    @Test("A level is saved once, and not under warning if error has it")
    func savesLevelsOnce() {
        let error = AnyCodable(["open"])
        #expect(Self.savedWarnings(["warning": AnyCodable(["open", "public"]), "error": error]) == ["public"])
        #expect(Self.savedWarnings(["warning": AnyCodable(["internal", "internal"])]) == ["internal"])
        #expect(Self.savedWarnings(["warning": AnyCodable(["open", "public", "open"])]) == nil)
        #expect(Self.savedWarnings(["warning": AnyCodable(["open"]), "error": error]) == nil)
    }

    @Test("What SwiftLint can't read under error leaves the default under warning", arguments: [
        AnyCodable([5]), AnyCodable(["bogus"]), AnyCodable("bogus"), AnyCodable(["package", "package"])
    ])
    func ignoresUnreadableErrors(error: AnyCodable) {
        let values = RuleParameterValues(readFrom: RuleConfiguration(parameters: ["error": error]))
        #expect(values.arrayValue(for: Self.accessLevels) == ["open", "public"])
        #expect(values.overrides(of: [Self.accessLevels]) == ["error": error])
    }

    @Test("A number under warning isn't replaced when error can't be read", arguments: [
        AnyCodable([300]), AnyCodable("300"), AnyCodable("abc"), AnyCodable("open"), AnyCodable(["open"])
    ])
    func correctsErrorLimit(error: AnyCodable) {
        let limits = ["warning": 120, "error": 200].map { name, limit in
            RuleParameter(name: name, type: .integer, defaultValue: AnyCodable(limit))
        }
        var values = RuleParameterValues(readFrom: RuleConfiguration(parameters: ["error": error]))
        values.values["error"] = AnyCodable(300)
        #expect(values.overrides(of: limits) == ["error": AnyCodable(300)])
        values.setHasErrorLevel(false)
        #expect(values.overrides(of: limits) == ["warning": AnyCodable(120)])
    }
}
