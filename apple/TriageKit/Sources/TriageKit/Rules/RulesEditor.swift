import ClassAppTriage
import Foundation
import Observation

/// A rule in an editable list. Its id stays the same while the rule moves and changes.
public struct EditableRule: Hashable, Sendable, Identifiable {
    public let id: UUID
    public var rule: TriageRule

    init(_ rule: TriageRule) {
        id = UUID()
        self.rule = rule
    }
}

/// What a person does to the rules.
public enum RulesChange: Sendable {
    /// Adds the rule at the end of a group.
    case add(TriageRule, to: TriageCategory)
    /// Replaces a rule. In another group, it goes to the end.
    case update(EditableRule.ID, TriageRule, in: TriageCategory)
    case remove(Set<EditableRule.ID>)
    /// Moves rules before the one that is at this index now.
    case move(Set<EditableRule.ID>, to: TriageCategory, at: Int)
    /// Moves rules one place up or down in their groups.
    case shift(Set<EditableRule.ID>, up: Bool)
    /// Replaces every rule, such as with those of a file.
    case replaceAll(TriageConfig)
}

/// The rules as an editable list. Each change is saved at once, classifies the messages again, and can
/// be undone.
///
/// Every change of the rules must go through it, because undo brings back all rules as they were.
@MainActor @Observable
public final class RulesEditor {
    struct Groups: Equatable {
        var important: [EditableRule]
        var routine: [EditableRule]

        init(_ config: TriageConfig) {
            important = config.important.map(EditableRule.init)
            routine = config.routine.map(EditableRule.init)
        }

        var config: TriageConfig { TriageConfig(important: important.map(\.rule), routine: routine.map(\.rule)) }

        subscript(group: TriageCategory) -> [EditableRule] {
            get { group == .important ? important : routine }
            set { if group == .important { important = newValue } else { routine = newValue } }
        }
    }

    private var groups: Groups
    /// The last change could not be saved, and the rules are as before.
    public var hasStorageProblem = false

    @ObservationIgnored private let store: RulesStore
    @ObservationIgnored private weak var lastUndoManager: UndoManager?

    public init(store: RulesStore) {
        self.store = store
        groups = Groups(store.config)
    }

    public var config: TriageConfig { store.config }

    public func rules(in group: TriageCategory) -> [EditableRule] { groups[group] }

    public func rule(_ id: EditableRule.ID) -> TriageRule? {
        (groups.important + groups.routine).first { $0.id == id }?.rule
    }

    public func group(of id: EditableRule.ID) -> TriageCategory? {
        TriageCategory.allCases.first { groups[$0].contains { $0.id == id } }
    }

    /// Whether the change would do something now.
    public func canPerform(_ change: RulesChange) -> Bool { result(of: change) != groups }

    /// Makes the change. `name` says in the Edit menu what is undone.
    ///
    /// The result is false when the rules could not be saved.
    @discardableResult
    public func perform(_ change: RulesChange, undoManager: UndoManager? = nil, name: String = "") -> Bool {
        let next = result(of: change)
        return next == groups || show(next, undoManager: undoManager, name: name)
    }

    private func show(_ next: Groups, undoManager: UndoManager?, name: String) -> Bool {
        let previous = groups
        do {
            try store.save(next.config)
        } catch {
            hasStorageProblem = true
            return false
        }
        groups = next
        // Undo brings back all rules, so the steps of another window would also take back this change.
        if lastUndoManager !== undoManager { lastUndoManager?.removeAllActions(withTarget: self) }
        lastUndoManager = undoManager
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] editor in
            _ = editor.show(previous, undoManager: undoManager, name: name)
        }
        undoManager?.setActionName(name)
        return true
    }

    private func result(of change: RulesChange) -> Groups {
        var next = groups
        switch change {
        case .add(let rule, let group):
            next[group].append(EditableRule(rule))
        case .update(let id, let rule, let group):
            guard let old = self.group(of: id), let index = next[old].firstIndex(where: { $0.id == id }) else { break }
            next[old][index].rule = rule
            if old != group { next[group].append(next[old].remove(at: index)) }
        case .remove(let ids):
            for group in TriageCategory.allCases { next[group].removeAll { ids.contains($0.id) } }
        case .move(let ids, let group, let index):
            let moved = (next.important + next.routine).filter { ids.contains($0.id) }
            let place = next[group].prefix(index).count { !ids.contains($0.id) }
            for group in TriageCategory.allCases { next[group].removeAll { ids.contains($0.id) } }
            next[group].insert(contentsOf: moved, at: place)
        case .shift(let ids, let up):
            for group in TriageCategory.allCases { next[group] = shifted(next[group], ids, up: up) }
        case .replaceAll(let config):
            // The same rules keep their ids, so that nothing changes on the screen.
            if config != next.config { next = Groups(config) }
        }
        return next
    }

    private func shifted(_ rules: [EditableRule], _ ids: Set<EditableRule.ID>, up: Bool) -> [EditableRule] {
        var rules = rules
        let step = up ? -1 : 1
        for index in up ? Array(rules.indices) : rules.indices.reversed() {
            let other = index + step
            // Rules that are already at the edge stay together.
            guard rules.indices.contains(other), ids.contains(rules[index].id), !ids.contains(rules[other].id) else {
                continue
            }
            rules.swapAt(index, other)
        }
        return rules
    }
}
