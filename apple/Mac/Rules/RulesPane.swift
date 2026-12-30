import ClassAppTriage
import SwiftUI
import TriageKit

/// The rules in the settings. Milestone M3 makes them editable.
struct RulesPane: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let config = app.services.rules.config
        Form {
            section(.Rules.important, config.important, help: .Rules.help)
            section(.Rules.routine, config.routine)
        }
        .formStyle(.grouped)
    }

    private func section(
        _ title: LocalizedStringResource, _ rules: [TriageRule], help: LocalizedStringResource? = nil
    ) -> some View {
        Section {
            if rules.isEmpty { Text(.Rules.none).foregroundStyle(.secondary) }
            ForEach(Array(rules.enumerated()), id: \.offset) { _, rule in
                LabeledContent {
                    Text(verbatim: rule.conditions)
                } label: {
                    Text(verbatim: rule.name.isEmpty ? String(localized: .Rules.unnamed) : rule.name)
                }
            }
        } header: {
            Text(title)
            if let help {
                Text(help)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

extension TriageRule {
    /// What the rule looks for, in words.
    var conditions: String {
        func join(_ values: [some CustomStringConvertible]) -> String {
            values.map(\.description).joined(separator: ", ")
        }
        let parts: [(Bool, LocalizedStringResource)] = [
            (labels.isEmpty, .Rules.conditionLabel(values: join(labels))),
            (labelIDs.isEmpty, .Rules.conditionLabelID(values: join(labelIDs))),
            (senders.isEmpty, .Rules.conditionSender(values: join(senders))),
            (senderIDs.isEmpty, .Rules.conditionSenderID(values: join(senderIDs))),
            (summaryPrefixes.isEmpty, .Rules.conditionPrefix(values: join(summaryPrefixes))),
            (summaryContains.isEmpty, .Rules.conditionContains(values: join(summaryContains))),
        ]
        let filled = parts.filter { !$0.0 }.map { String(localized: $0.1) }
        return filled.isEmpty
            ? String(localized: .Rules.noConditions) : filled.formatted(.list(type: .and))
    }
}
