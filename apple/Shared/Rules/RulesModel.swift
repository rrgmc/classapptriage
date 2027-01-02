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

    /// Replaces the rules with those of a file or a text. The result says why it cannot.
    func replaceRules(
        undoManager: UndoManager?, with read: () throws(RulesFileProblem) -> RulesFile
    ) -> LocalizedStringResource? {
        do {
            perform(.replaceAll(try read().config), undoManager: undoManager)
            return nil
        } catch {
            return error.text
        }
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
