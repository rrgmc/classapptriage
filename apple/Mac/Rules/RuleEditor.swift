import ClassAppTriage
import SwiftUI
import TriageKit

/// Edits one rule in a sheet.
struct RuleEditor: View {
    @State var draft: RuleDraft
    /// Saves the rule.
    let save: (RulesChange) -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var showsAdvanced = false
    @FocusState private var isNameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField(.Rules.name, text: $draft.name)
                        .focused($isNameFocused)
                    Picker(.Rules.group, selection: $draft.group) {
                        Text(.Rules.important).tag(TriageCategory.important)
                        Text(.Rules.routine).tag(TriageCategory.routine)
                    }
                } header: {
                    Text(draft.ruleID == nil ? .Rules.newTitle : .Rules.editTitle)
                }
                Section {
                    LabeledContent(.Rules.labels) {
                        HStack(spacing: 6) {
                            TextField(.Rules.labels, text: $draft.labels)
                                .labelsHidden()
                            labelMenu
                        }
                    }
                    TextField(.Rules.senders, text: $draft.senders)
                    TextField(.Rules.prefixes, text: $draft.summaryPrefixes)
                    TextField(.Rules.contains, text: $draft.summaryContains)
                } header: {
                    Text(.Rules.conditions)
                } footer: {
                    Text(.Rules.conditionsHelp)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                }
                Section(isExpanded: $showsAdvanced) {
                    TextField(.Rules.labelIDs, text: $draft.labelIDs)
                    TextField(.Rules.senderIDs, text: $draft.senderIDs)
                } header: {
                    Text(.Rules.advanced)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if let problem = draft.problem {
                    Text(problem.text)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(.Rules.cancel, role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(.Rules.save) {
                    save(draft.change)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draft.problem != nil)
            }
            .padding()
        }
        .frame(width: 500, height: showsAdvanced ? 580 : 490)
        .onAppear {
            showsAdvanced = !draft.labelIDs.isEmpty || !draft.senderIDs.isEmpty
            isNameFocused = true
        }
        .task { await app.rules.labels.load() }
    }

    /// The labels of the schools. The field next to it still accepts any other text.
    private var labelMenu: some View {
        Menu {
            ForEach(app.rules.labels.titles, id: \.self) { title in
                Toggle(isOn: Binding { draft.hasLabel(title) } set: { _ in draft.toggleLabel(title) }) {
                    Text(verbatim: title)
                }
            }
        } label: {
            Label(.Rules.chooseLabels, systemImage: "tag")
                .labelStyle(.iconOnly)
        }
        .fixedSize()
        .disabled(app.rules.labels.titles.isEmpty)
        .help(Text(.Rules.chooseLabels))
    }
}

extension RuleDraft.Problem {
    var text: LocalizedStringResource {
        switch self {
        case .noName: .Rules.problemName
        case .noCondition: .Rules.problemCondition
        case .invalidID: .Rules.problemID
        }
    }
}
