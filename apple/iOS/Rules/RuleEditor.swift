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
    @State private var original: RuleDraft?
    @State private var showsAdvanced = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    RuleField(title: .Rules.name, text: $draft.name).textInputAutocapitalization(.sentences)
                    Picker(.Rules.group, selection: $draft.group) {
                        Text(.Rules.important).tag(TriageCategory.important)
                        Text(.Rules.routine).tag(TriageCategory.routine)
                    }
                } footer: {
                    if draft.problem == .noName { Text(RuleDraft.Problem.noName.text) }
                }
                Section {
                    HStack {
                        RuleField(title: .Rules.labels, text: $draft.labels)
                        labelMenu
                    }
                    RuleField(title: .Rules.senders, text: $draft.senders)
                    RuleField(title: .Rules.prefixes, text: $draft.summaryPrefixes)
                    RuleField(title: .Rules.contains, text: $draft.summaryContains)
                } header: {
                    Text(.Rules.conditions)
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if draft.problem == .noCondition { Text(RuleDraft.Problem.noCondition.text) }
                        Text(.Rules.conditionsHelp)
                    }
                }
                Section {
                    DisclosureGroup(isExpanded: $showsAdvanced) {
                        RuleField(title: .Rules.labelIDs, text: $draft.labelIDs).keyboardType(.numbersAndPunctuation)
                        RuleField(title: .Rules.senderIDs, text: $draft.senderIDs).keyboardType(.numbersAndPunctuation)
                    } label: {
                        Text(.Rules.advanced)
                    }
                } footer: {
                    if draft.problem == .invalidID { Text(RuleDraft.Problem.invalidID.text) }
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(draft.ruleID == nil ? .Rules.newTitle : .Rules.editTitle))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(.Rules.save, role: .confirm) {
                        save(draft.change)
                        dismiss()
                    }
                    .disabled(draft.problem != nil)
                }
            }
        }
        // A swipe does not throw away what the person wrote.
        .interactiveDismissDisabled(original.map { $0 != draft } ?? false)
        .onAppear {
            if original != nil { return }
            original = draft
            showsAdvanced = !draft.labelIDs.isEmpty || !draft.senderIDs.isEmpty
        }
        .task { await app.rules.labels.load() }
    }

    /// The labels of the schools. The field next to it still accepts any other text.
    @ViewBuilder private var labelMenu: some View {
        if !app.rules.labels.titles.isEmpty {
            Menu(.Rules.chooseLabels, systemImage: "tag") {
                ForEach(app.rules.labels.titles, id: \.self) { title in
                    Toggle(isOn: Binding { draft.hasLabel(title) } set: { _ in draft.toggleLabel(title) }) {
                        Text(verbatim: title)
                    }
                }
            }
            .labelStyle(.iconOnly)
            .menuActionDismissBehavior(.disabled)
        }
    }
}

/// A text field below its name, which stays there when the field has a text.
private struct RuleField: View {
    let title: LocalizedStringResource
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            TextField(text: $text, axis: .vertical) { Text(title) }
                .labelsHidden()
                .accessibilityLabel(Text(title))
        }
    }
}
