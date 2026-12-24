//
//  RuleParameterValuesTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Tests for the typed parameter value resolver. Each test asserts a single
//  branch of the fallback chain (stored → default → zero) so any regression
//  in the resolver produces a focused failure.
//

@testable import SwiftLintRuleStudioCore
import Testing

@Suite("RuleParameterValues")
struct RuleParameterValuesTests {

    // MARK: - intValue

    @Test("intValue returns stored Int when present and correctly typed")
    func intValueReturnsStored() {
        let param = RuleParameter(name: "max", type: .integer, defaultValue: AnyCodable(80))
        let resolver = RuleParameterValues(values: ["max": AnyCodable(120)])
        #expect(resolver.intValue(for: param) == 120)
    }

    @Test("intValue falls back to default when stored value is wrong type")
    func intValueFallsBackOnWrongStoredType() {
        let param = RuleParameter(name: "max", type: .integer, defaultValue: AnyCodable(80))
        let resolver = RuleParameterValues(values: ["max": AnyCodable("not an int")])
        #expect(resolver.intValue(for: param) == 80)
    }

    @Test("intValue falls back to default when value is absent")
    func intValueFallsBackOnAbsent() {
        let param = RuleParameter(name: "max", type: .integer, defaultValue: AnyCodable(80))
        let resolver = RuleParameterValues()
        #expect(resolver.intValue(for: param) == 80)
    }

    @Test("intValue returns 0 when default is wrong type and value is absent")
    func intValueReturnsZeroWhenDefaultWrongType() {
        let param = RuleParameter(name: "max", type: .integer, defaultValue: AnyCodable("not an int"))
        let resolver = RuleParameterValues()
        #expect(resolver.intValue(for: param) == 0)
    }

    // MARK: - boolValue

    @Test("boolValue returns stored Bool when present and correctly typed")
    func boolValueReturnsStored() {
        let param = RuleParameter(name: "strict", type: .boolean, defaultValue: AnyCodable(false))
        let resolver = RuleParameterValues(values: ["strict": AnyCodable(true)])
        #expect(resolver.boolValue(for: param) == true)
    }

    @Test("boolValue falls back to default when stored value is wrong type")
    func boolValueFallsBackOnWrongStoredType() {
        let param = RuleParameter(name: "strict", type: .boolean, defaultValue: AnyCodable(true))
        let resolver = RuleParameterValues(values: ["strict": AnyCodable("yes")])
        #expect(resolver.boolValue(for: param) == true)
    }

    @Test("boolValue falls back to default when value is absent")
    func boolValueFallsBackOnAbsent() {
        let param = RuleParameter(name: "strict", type: .boolean, defaultValue: AnyCodable(true))
        let resolver = RuleParameterValues()
        #expect(resolver.boolValue(for: param) == true)
    }

    @Test("boolValue returns false when default is wrong type and value is absent")
    func boolValueReturnsFalseWhenDefaultWrongType() {
        let param = RuleParameter(name: "strict", type: .boolean, defaultValue: AnyCodable(1))
        let resolver = RuleParameterValues()
        #expect(resolver.boolValue(for: param) == false)
    }

    // MARK: - stringValue

    @Test("stringValue returns stored String when present and correctly typed")
    func stringValueReturnsStored() {
        let param = RuleParameter(name: "label", type: .string, defaultValue: AnyCodable("default"))
        let resolver = RuleParameterValues(values: ["label": AnyCodable("custom")])
        #expect(resolver.stringValue(for: param) == "custom")
    }

    @Test("stringValue falls back to default when stored value is wrong type")
    func stringValueFallsBackOnWrongStoredType() {
        let param = RuleParameter(name: "label", type: .string, defaultValue: AnyCodable("default"))
        let resolver = RuleParameterValues(values: ["label": AnyCodable(42)])
        #expect(resolver.stringValue(for: param) == "default")
    }

    @Test("stringValue falls back to default when value is absent")
    func stringValueFallsBackOnAbsent() {
        let param = RuleParameter(name: "label", type: .string, defaultValue: AnyCodable("default"))
        let resolver = RuleParameterValues()
        #expect(resolver.stringValue(for: param) == "default")
    }

    @Test("stringValue returns empty when default is wrong type and value is absent")
    func stringValueReturnsEmptyWhenDefaultWrongType() {
        let param = RuleParameter(name: "label", type: .string, defaultValue: AnyCodable(42))
        let resolver = RuleParameterValues()
        #expect(resolver.stringValue(for: param).isEmpty)
    }

    // MARK: - arrayValue

    @Test("arrayValue returns stored [String] when present")
    func arrayValueReturnsStoredStringArray() {
        let param = RuleParameter(name: "items", type: .array, defaultValue: AnyCodable([String]()))
        let resolver = RuleParameterValues(values: ["items": AnyCodable(["alpha", "beta"])])
        #expect(resolver.arrayValue(for: param) == ["alpha", "beta"])
    }

    @Test("arrayValue converts heterogeneous stored array via String(describing:)")
    func arrayValueConvertsMixedStored() {
        let mixed: [Any] = ["one", 2, true]
        let param = RuleParameter(name: "items", type: .array, defaultValue: AnyCodable([String]()))
        let resolver = RuleParameterValues(values: ["items": AnyCodable(mixed)])
        #expect(resolver.arrayValue(for: param) == ["one", "2", "true"])
    }

    @Test("arrayValue falls back to default array when value is absent")
    func arrayValueFallsBackToDefault() {
        let param = RuleParameter(name: "items", type: .array, defaultValue: AnyCodable(["only"]))
        let resolver = RuleParameterValues()
        #expect(resolver.arrayValue(for: param) == ["only"])
    }

    @Test("arrayValue converts non-String default elements via String(describing:)")
    func arrayValueConvertsNonStringDefault() {
        // Defaults declared as [Int] surface through AnyCodable as [Any]; the
        // resolver must stringify them for the editor's text-based array UI.
        let intDefault: [Any] = [1, 2, 3]
        let param = RuleParameter(name: "items", type: .array, defaultValue: AnyCodable(intDefault))
        let resolver = RuleParameterValues()
        #expect(resolver.arrayValue(for: param) == ["1", "2", "3"])
    }

    @Test("arrayValue returns empty when neither stored nor default is an array")
    func arrayValueReturnsEmptyWhenNoArray() {
        let param = RuleParameter(name: "items", type: .array, defaultValue: AnyCodable("not an array"))
        let resolver = RuleParameterValues()
        #expect(resolver.arrayValue(for: param).isEmpty)
    }

    @Test("arrayValue prefers stored value over default when both are present")
    func arrayValuePrefersStoredOverDefault() {
        let param = RuleParameter(name: "items", type: .array, defaultValue: AnyCodable(["default"]))
        let resolver = RuleParameterValues(values: ["items": AnyCodable(["stored"])])
        #expect(resolver.arrayValue(for: param) == ["stored"])
    }

    // MARK: - setValue

    @Test("setValue stores Int and is observable via subsequent intValue read")
    func setValueRoundTripsInt() {
        let param = RuleParameter(name: "max", type: .integer, defaultValue: AnyCodable(0))
        var resolver = RuleParameterValues()
        resolver.setValue(99, for: param)
        #expect(resolver.intValue(for: param) == 99)
        #expect(resolver.values["max"]?.value as? Int == 99)
    }

    @Test("setValue stores Bool and is observable via subsequent boolValue read")
    func setValueRoundTripsBool() {
        let param = RuleParameter(name: "strict", type: .boolean, defaultValue: AnyCodable(false))
        var resolver = RuleParameterValues()
        resolver.setValue(true, for: param)
        #expect(resolver.boolValue(for: param) == true)
    }

    @Test("setValue stores String and is observable via subsequent stringValue read")
    func setValueRoundTripsString() {
        let param = RuleParameter(name: "label", type: .string, defaultValue: AnyCodable(""))
        var resolver = RuleParameterValues()
        resolver.setValue("hello", for: param)
        #expect(resolver.stringValue(for: param) == "hello")
    }

    @Test("setValue stores [String] and is observable via subsequent arrayValue read")
    func setValueRoundTripsArray() {
        let param = RuleParameter(name: "items", type: .array, defaultValue: AnyCodable([String]()))
        var resolver = RuleParameterValues()
        resolver.setValue(["a", "b"], for: param)
        #expect(resolver.arrayValue(for: param) == ["a", "b"])
    }

    @Test("setValue overwrites prior value at the same key")
    func setValueOverwritesPrior() {
        let param = RuleParameter(name: "max", type: .integer, defaultValue: AnyCodable(0))
        var resolver = RuleParameterValues(values: ["max": AnyCodable(10)])
        resolver.setValue(20, for: param)
        #expect(resolver.intValue(for: param) == 20)
    }

    // MARK: - sanitizedArrayItem

    @Test("sanitizedArrayItem returns nil for empty string")
    func sanitizedArrayItemRejectsEmpty() {
        #expect(RuleParameterValues.sanitizedArrayItem("") == nil)
    }

    @Test("sanitizedArrayItem returns nil for whitespace-only string")
    func sanitizedArrayItemRejectsWhitespaceOnly() {
        #expect(RuleParameterValues.sanitizedArrayItem("   ") == nil)
        #expect(RuleParameterValues.sanitizedArrayItem("\t \t") == nil)
    }

    @Test("sanitizedArrayItem trims leading and trailing whitespace")
    func sanitizedArrayItemTrimsSurroundingWhitespace() {
        #expect(RuleParameterValues.sanitizedArrayItem("  hello  ") == "hello")
        #expect(RuleParameterValues.sanitizedArrayItem("\tfoo") == "foo")
        #expect(RuleParameterValues.sanitizedArrayItem("bar\t") == "bar")
    }

    @Test("sanitizedArrayItem passes already-clean strings through unchanged")
    func sanitizedArrayItemPassesCleanStringsThrough() {
        #expect(RuleParameterValues.sanitizedArrayItem("clean") == "clean")
        #expect(RuleParameterValues.sanitizedArrayItem("with spaces inside") == "with spaces inside")
    }

    // MARK: - Warning and error levels

    private static let limits = [
        RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120)),
        RuleParameter(name: "error", type: .integer, defaultValue: AnyCodable(200)),
        RuleParameter(name: "ignores_urls", type: .boolean, defaultValue: AnyCodable(false)),
    ]

    private struct LevelCase: Sendable {
        let file: [String: Int]
        let written: [String: Int]
        var hasErrorLevel = true

        var settings: RuleConfiguration { RuleConfiguration(parameters: file.mapValues(AnyCodable.init)) }
        var writtenValues: [String: AnyCodable] { written.mapValues(AnyCodable.init) }
    }

    /// SwiftLint 0.65.1 reads each file and what is written for it as the same levels.
    nonisolated private static let unchanged: [LevelCase] = [
        LevelCase(file: ["warning": 150, "error": 200], written: ["warning": 150, "error": 200]),
        LevelCase(file: ["warning": 150, "error": 180], written: ["warning": 150, "error": 180]),
        LevelCase(file: ["warning": 120, "error": 180], written: ["error": 180]),
        LevelCase(file: ["warning": 120, "error": 200], written: [:]),
        LevelCase(file: ["error": 180], written: ["error": 180]),
        LevelCase(file: ["error": 200], written: [:]),
        LevelCase(file: [:], written: [:]),
        LevelCase(file: ["warning": 150], written: ["warning": 150], hasErrorLevel: false),
        LevelCase(file: ["warning": 120], written: ["warning": 120], hasErrorLevel: false),
    ]

    @Test("Reading a file and writing it leaves the levels SwiftLint goes by as they are", arguments: unchanged)
    private func levelsStay(_ testCase: LevelCase) {
        let values = RuleParameterValues(readFrom: testCase.settings)
        #expect(values.hasErrorLevel == testCase.hasErrorLevel)
        #expect(values.overrides(of: Self.limits) == testCase.writtenValues)
        #expect(values.overrides(of: nil) == testCase.settings.parameters)
    }

    nonisolated private static let newWarning: [LevelCase] = [
        LevelCase(file: [:], written: ["warning": 150, "error": 200]),
        LevelCase(file: ["error": 180], written: ["warning": 150, "error": 180]),
        LevelCase(file: ["warning": 130], written: ["warning": 150]),
        LevelCase(file: ["warning": 130, "error": 200], written: ["warning": 150, "error": 200]),
    ]

    @Test("A new warning level leaves the error level as it is shown", arguments: newWarning)
    private func newWarningLevel(_ testCase: LevelCase) {
        var values = RuleParameterValues(readFrom: testCase.settings)
        values.setValue(150, for: Self.limits[0])
        #expect(values.overrides(of: Self.limits) == testCase.writtenValues)
    }

    @Test("Turning the error level off writes the warning level alone, and turning it on brings the default")
    func errorLevelOffAndOn() {
        var values = RuleParameterValues(values: ["error": AnyCodable(180)])
        values.setHasErrorLevel(false)
        #expect(!values.hasErrorLevel)
        #expect(values.overrides(of: Self.limits) == ["warning": AnyCodable(120)])

        values.setValue(150, for: Self.limits[0])
        values.setHasErrorLevel(true)
        #expect(values.intValue(for: Self.limits[1]) == 200)
        #expect(values.overrides(of: Self.limits) == ["warning": AnyCodable(150), "error": AnyCodable(200)])

        values.setValue(170, for: Self.limits[1])
        values.setHasErrorLevel(true)
        #expect(values.intValue(for: Self.limits[1]) == 170, "It had one already.")
    }

    @Test("Levels SwiftLint can't read, and an option of another rule called error, are left alone")
    func otherValues() {
        let broken = ["warning": AnyCodable("long")]
        let read = RuleParameterValues(readFrom: RuleConfiguration(parameters: broken))
        #expect(read.overrides(of: Self.limits) == broken)
        let onlyWarning = [Self.limits[0]]
        let values = RuleParameterValues(values: ["warning": AnyCodable(150)])
        #expect(values.overrides(of: onlyWarning) == values.values)

        #expect(RuleParameterValues.isErrorLevel(Self.limits[1], among: Self.limits))
        #expect(!RuleParameterValues.isErrorLevel(Self.limits[0], among: Self.limits))
        #expect(!RuleParameterValues.isErrorLevel(Self.limits[1], among: [Self.limits[1]]))
    }

    // MARK: - Overrides

    @Test("overrides(of:) leaves out what is the default, and keeps an option that isn't in the list")
    func overridesLeaveOutDefaults() {
        let parameters = [
            RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120)),
            RuleParameter(name: "ignores_urls", type: .boolean, defaultValue: AnyCodable(false)),
        ]
        let values = RuleParameterValues(values: [
            "warning": AnyCodable(120), "ignores_urls": AnyCodable(true), "min_length": AnyCodable(["warning": 2]),
        ])

        #expect(values.overrides(of: parameters).keys.sorted() == ["ignores_urls", "min_length"])
        #expect(values.overrides(of: nil) == values.values)
    }
}
