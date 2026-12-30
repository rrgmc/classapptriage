import ClassAppTriage
import SwiftUI
import TriageKit

/// The rules as the screens change them.
@Observable
final class RulesModel {
    let editor: RulesEditor
    let labels: LabelCatalog
    /// The rule that is open in the settings.
    var draft: RuleDraft?

    init(services: TriageServices) {
        editor = RulesEditor(store: services.rules)
        labels = LabelCatalog(services: services)
    }

    /// The result is false when the rules could not be saved.
    @discardableResult
    func perform(_ change: RulesChange, undoManager: UndoManager?) -> Bool {
        editor.perform(change, undoManager: undoManager, name: String(localized: change.title))
    }

    /// Opens a rule in the settings.
    func edit(_ id: EditableRule.ID) {
        guard let rule = editor.rule(id), let group = editor.group(of: id) else { return }
        draft = RuleDraft(rule, id: id, group: group)
    }
}

extension RulesChange {
    /// What the Edit menu says after "Undo".
    var title: LocalizedStringResource {
        switch self {
        case .add: .Rules.undoAdd
        case .update: .Rules.undoEdit
        case .remove(let ids): ids.count == 1 ? .Rules.undoDelete : .Rules.undoDeleteSeveral
        case .move, .shift: .Rules.undoMove
        case .replaceAll: .Rules.undoReplace
        }
    }
}

// MARK: - A rule from messages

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

/// Says that a change of the rules could not be saved.
struct RulesStorageAlert: ViewModifier {
    @Binding var hasProblem: Bool
    /// The alert waits while the editor is still open over the window.
    var isCovered: Bool

    func body(content: Content) -> some View {
        content.alert(
            Text(.Rules.problemStorage), isPresented: Binding { hasProblem && !isCovered } set: { hasProblem = $0 }
        ) {
        } message: {
            Text(.Rules.problemStorageHelp)
        }
    }
}
