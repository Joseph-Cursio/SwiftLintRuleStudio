//
//  ArrayParameterRow.swift
//  SwiftLintRuleStudio
//
//  The control for a rule option that is a list
//

import SwiftLintRuleStudioCore
import SwiftUI

/// Shows the entries of a list, takes one out, and adds one at the end.
struct ArrayParameterRow: View {
    let param: RuleParameter
    @Binding var options: RuleParameterValues
    let hasOverride: Bool
    let reset: () -> Void
    @State private var newItem: String = ""

    private var values: [String] {
        options.arrayValue(for: param)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header

            ForEach(Array(values.enumerated()), id: \.offset) { index, item in
                HStack {
                    Text(item)
                        .font(.body)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        options.removeEntry(at: index, from: param)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(.red)
                            .accessibilityLabel("Remove item")
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 2)
            }

            if options.entryKind(for: param) == .block {
                Text("To add an entry, edit the configuration file.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                addItemRow
            }
        }
    }

    private var prompt: String {
        switch options.entryKind(for: param) {
        case .number: "Add number..."
        case .list: "Add item, or several with commas..."
        case .text, .block: "Add item..."
        }
    }

    private func addItem() {
        guard options.canAddEntry(newItem, to: param) else { return }
        options.addEntry(newItem, to: param)
        newItem = ""
    }

    private var addItemRow: some View {
        HStack {
            TextField(prompt, text: $newItem)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    addItem()
                }

            Button {
                addItem()
            } label: {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel("Add item")
            }
            .buttonStyle(.plain)
            .disabled(!options.canAddEntry(newItem, to: param))
        }
    }

    private var header: some View {
        HStack {
            Text(param.name)
                .font(.body)
                .fontWeight(.medium)

            if let desc = param.description {
                HelpPopover(text: desc)
            }

            Spacer()

            if hasOverride {
                let defaultCount = (param.defaultValue.value as? [Any])?.count ?? 0
                Button("Reset", action: reset)
                    .buttonStyle(.bordered)
                    .tint(.orange)
                    .controlSize(.small)
                    .font(.caption)
                    .help("Reset to default (\(defaultCount) items)")
            }

            Text("\(values.count) items")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
