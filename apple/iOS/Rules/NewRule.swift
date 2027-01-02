import SwiftUI
import TriageKit

/// The item that makes a rule from a message, in the menu of the open message and in that of a row.
struct NewRuleButton: View {
    let screen: MainScreenModel
    let message: ListedMessage

    var body: some View {
        Button(.Rules.newFromMessage, systemImage: "line.3.horizontal.decrease") {
            screen.ruleDraft = RuleDraft(from: [message])
        }
    }
}

/// Opens the editor over the tabs.
struct NewRuleSheet: ViewModifier {
    @Bindable var screen: MainScreenModel
    @Environment(AppModel.self) private var app
    @Environment(\.undoManager) private var undoManager
    @State private var hasProblem = false

    func body(content: Content) -> some View {
        content
            .sheet(item: $screen.ruleDraft) { draft in
                RuleEditor(draft: draft) { change in
                    hasProblem = !app.rules.perform(change, undoManager: undoManager)
                    // The alert is here, and not also in the settings.
                    app.rules.editor.hasStorageProblem = false
                }
            }
            .modifier(RulesStorageAlert(hasProblem: $hasProblem, isCovered: screen.ruleDraft != nil))
            .onDisappear { screen.ruleDraft = nil }
    }
}
