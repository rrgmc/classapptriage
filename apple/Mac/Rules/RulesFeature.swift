import SwiftUI
import TriageKit

// A rule from messages.

extension MainWindowModel {
    /// Opens the editor with a rule for the senders and the labels of the messages.
    func makeRule(from keys: Set<MessageKey>) {
        let messages = messages.filter { keys.contains($0.key) }
        if !messages.isEmpty { ruleDraft = RuleDraft(from: messages) }
    }
}

/// The item that makes a rule from the selected messages, in the Message menu.
struct RulesMessageMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        NewRuleButton(window: window, keys: Set(window?.selectedMessages.map(\.key) ?? []))
        Divider()
    }
}

/// The same item for messages that were clicked with the right button.
struct RulesContextMenuItems: View {
    let window: MainWindowModel
    let keys: Set<MessageKey>

    var body: some View {
        NewRuleButton(window: window, keys: keys)
        Divider()
    }
}

private struct NewRuleButton: View {
    let window: MainWindowModel?
    let keys: Set<MessageKey>

    var body: some View {
        Button(.Rules.newFromMessage) { window?.makeRule(from: keys) }
            .disabled(keys.isEmpty)
    }
}

/// Opens the editor over the main window.
struct NewRuleSheet: ViewModifier {
    @Bindable var window: MainWindowModel
    @Environment(AppModel.self) private var app
    @Environment(\.undoManager) private var undoManager
    @State private var hasProblem = false

    func body(content: Content) -> some View {
        content
            .sheet(item: $window.ruleDraft) { draft in
                RuleEditor(draft: draft) { change in
                    hasProblem = !app.rules.perform(change, undoManager: undoManager)
                    // The alert is here, and not also in the settings.
                    app.rules.editor.hasStorageProblem = false
                }
            }
            .modifier(RulesStorageAlert(hasProblem: $hasProblem, isCovered: window.ruleDraft != nil))
    }
}
