//
//  IntegerParameterRow.swift
//  SwiftLintRuleStudio
//
//  The rule parameter editor's row for a number
//

import SwiftLintRuleStudioCore
import SwiftUI

struct IntegerParameterRow: View {
    let param: RuleParameter
    @Binding var value: Int
    /// Whether the rule has this level, for an error level, which it can do without.
    var hasLevel: Binding<Bool>?
    let hasOverride: Bool
    let reset: () -> Void

    private var isOff: Bool { hasLevel?.wrappedValue == false }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(param.name)
                    .font(.body)
                    .fontWeight(.medium)

                if let desc = param.description {
                    HelpPopover(text: desc)
                }

                if let hasLevel {
                    Toggle("", isOn: hasLevel)
                        .labelsHidden()
                        .accessibilityLabel("Use an error level")
                }

                Spacer()
            }

            if isOff {
                noLevel
            } else {
                controls
            }
        }
    }

    private var noLevel: some View {
        HStack(spacing: 12) {
            Text("None. Every violation is a warning.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            defaultIndicator
        }
    }

    @ViewBuilder
    private var defaultIndicator: some View {
        if let defaultInt = param.defaultValue.value as? Int {
            DefaultIndicator(
                label: "Default: \(defaultInt)",
                isOverridden: hasOverride && (isOff || value != defaultInt),
                reset: reset
            )
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Slider(
                value: Binding(
                    get: { Double(value) },
                    set: { value = Int($0) }
                ),
                in: 1...500
            )
            .frame(maxWidth: 200)
            .accessibilityLabel(param.name)
            .accessibilityValue("\(value)")

            TextField(
                "Value",
                value: $value,
                format: .number
            )
            .textFieldStyle(.roundedBorder)
            .frame(width: 70)

            Stepper("", value: $value, in: 1...10_000)
                .labelsHidden()
                .accessibilityLabel(param.name)
                .accessibilityValue("\(value)")

            Spacer()

            defaultIndicator
        }
    }
}
