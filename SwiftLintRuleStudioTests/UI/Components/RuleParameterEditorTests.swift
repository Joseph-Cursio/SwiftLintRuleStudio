//
//  RuleParameterEditorTests.swift
//  SwiftLintRuleStudioTests
//
//  Accessibility regression for P1.4: the Slider / Stepper / Toggle that edit a
//  rule parameter had no accessible name, so VoiceOver announced a bare
//  "Slider"/"Stepper"/"Switch" with no indication of which parameter they control.
//

@testable import SwiftLintRuleStudio
import SwiftLintRuleStudioCore
import SwiftUI
import Testing
import ViewInspector

@MainActor
struct RuleParameterEditorTests {
    private struct HostView: View {
        let parameters: [RuleParameter]
        // swiftlint:disable:next unused_declaration - read only through its $binding
        @State private var values: [String: AnyCodable] = [:]

        init(parameters: [RuleParameter], values: [String: AnyCodable] = [:]) {
            self.parameters = parameters
            _values = State(initialValue: values)
        }

        var body: some View {
            RuleParameterEditor(parameters: parameters, values: $values)
        }
    }

    @Test("Integer parameter Slider is labeled with the parameter name")
    func testSliderLabeled() throws {
        let param = RuleParameter(name: "line_length", type: .integer, defaultValue: AnyCodable(100))
        let host = HostView(parameters: [param])
        let slider = try host.inspect().find(ViewType.Slider.self)
        #expect(try slider.accessibilityLabel().string() == "line_length")
    }

    @Test("Integer parameter Stepper is labeled with the parameter name")
    func testStepperLabeled() throws {
        let param = RuleParameter(name: "line_length", type: .integer, defaultValue: AnyCodable(100))
        let host = HostView(parameters: [param])
        let stepper = try host.inspect().find(ViewType.Stepper.self)
        #expect(try stepper.accessibilityLabel().string() == "line_length")
    }

    @Test("Boolean parameter Toggle is labeled with the parameter name")
    func testToggleLabeled() throws {
        let param = RuleParameter(name: "validates_start", type: .boolean, defaultValue: AnyCodable(false))
        let host = HostView(parameters: [param])
        let toggle = try host.inspect().find(ViewType.Toggle.self)
        #expect(try toggle.accessibilityLabel().string() == "validates_start")
    }

    private static let levels = [
        RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120)),
        RuleParameter(name: "error", type: .integer, defaultValue: AnyCodable(200)),
    ]

    @Test("Without an error level the editor says so, in place of a number")
    func testNoErrorLevel() throws {
        let values = RuleParameterValues(readFrom: RuleConfiguration(parameters: ["warning": AnyCodable(150)]))
        let editor = try HostView(parameters: Self.levels, values: values.values).inspect()
        let toggle = try editor.find(ViewType.Toggle.self)
        #expect(try toggle.accessibilityLabel().string() == "Use an error level")
        #expect(try !toggle.isOn())
        #expect(editor.findAll(ViewType.Slider.self).count == 1, "the warning level's")
        #expect(throws: Never.self) { try editor.find(text: "None. Every violation is a warning.") }
        #expect(try !editor.find(button: "Default: 200").isDisabled())
    }

    @Test("Only the error level beside a warning level can be turned off")
    func testErrorLevelToggle() throws {
        let editor = try HostView(parameters: Self.levels).inspect()
        #expect(try editor.find(ViewType.Toggle.self).isOn())
        #expect(editor.findAll(ViewType.Toggle.self).count == 1)
        #expect(editor.findAll(ViewType.Slider.self).count == 2)

        let alone = try HostView(parameters: [Self.levels[1]]).inspect()
        #expect(alone.findAll(ViewType.Toggle.self).isEmpty)
    }
}
