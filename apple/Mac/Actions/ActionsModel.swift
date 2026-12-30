import Foundation
import Observation
import TriageKit

/// Marks messages as read or unread and deletes them, each as a step that Undo takes back.
///
/// The changes are visible at once. `ChangeDelivery` sends them.
@Observable
final class ActionsModel {
    /// The question before all messages of a mailbox are deleted.
    struct DeleteAllQuestion: Equatable {
        /// The messages that were in the mailbox when the question opened.
        var keys: [MessageKey]
        /// Whether the server has older ones, which stay.
        var hasMore: Bool
        /// Whether the list does not show all of them, such as during a search.
        var includesHidden: Bool
    }

    /// One command, for Undo and Redo.
    private final class Step {
        let kind: ChangeKind
        var keys: [MessageKey]
        /// The changes in the queue. Empty after Undo.
        var changes: Set<PendingChange.ID> = []
        var isDone = false
        /// What was selected before a deletion, when the deletion changed it.
        var selection: (mailbox: Mailbox?, keys: Set<MessageKey>)?

        init(kind: ChangeKind, keys: [MessageKey]) {
            self.kind = kind
            self.keys = keys
        }
    }

    var question: DeleteAllQuestion?
    /// Set when Undo came too late, because the server already had the deletion.
    var cameTooLate = false

    /// The window's undo manager.
    @ObservationIgnored weak var undoManager: UndoManager?
    @ObservationIgnored weak var window: MainWindowModel?
    @ObservationIgnored private let services: TriageServices
    /// The steps that can be undone or redone. The undo manager does not keep them alive.
    @ObservationIgnored private var steps: [Step] = []
    /// The work of the steps runs one after the other.
    @ObservationIgnored private var work: Task<Void, Never>?

    init(services: TriageServices) {
        self.services = services
        services.changes.onEvent { [weak self] in self?.follow($0) }
    }

    /// Waits until the store has the changes.
    func waitUntilDone() async { await work?.value }

    // MARK: - Commands

    func markRead(_ messages: [ListedMessage]) { mark(.read, messages.filter(\.canBeMarkedRead)) }

    func markUnread(_ messages: [ListedMessage]) { mark(.unread, messages.filter(\.canBeMarkedUnread)) }

    private func mark(_ kind: ChangeKind, _ messages: [ListedMessage]) {
        if messages.isEmpty { return }
        carryOut(Step(kind: kind, keys: messages.map(\.key)))
    }

    func delete(_ messages: [ListedMessage]) { delete(messages.map(\.key)) }

    private func delete(_ keys: [MessageKey]) {
        if keys.isEmpty { return }
        carryOut(Step(kind: .deleted, keys: keys))
    }

    /// Asks first. All messages of the mailbox are meant, also those that a search hides.
    func askToDeleteAll() {
        guard let window, let inbox = window.inbox, !window.wholeMailbox.isEmpty else { return }
        let keys = window.wholeMailbox.map(\.key)
        question = DeleteAllQuestion(
            keys: keys, hasMore: inbox.hasMore, includesHidden: !Set(keys).isSubset(of: window.messages.map(\.key)))
    }

    /// Deletes the messages of the question, without those that are gone by now.
    func deleteAll(_ question: DeleteAllQuestion) {
        delete(question.keys.filter { services.library.message($0) != nil })
    }

    // MARK: - Steps

    private func carryOut(_ step: Step) {
        cameTooLate = false
        steps.append(step)
        apply(step)
    }

    private func apply(_ step: Step) {
        step.isDone = true
        if step.kind == .deleted { selectNext(after: step) }
        offerUndo(of: step) { [weak self] in self?.undo($0) }
        let changes = services.changes
        enqueue { step.changes = Set((try? await changes.add(step.kind, to: step.keys))?.map(\.id) ?? []) }
    }

    private func undo(_ step: Step) {
        step.isDone = false
        offerUndo(of: step) { [weak self] in self?.apply($0) }
        enqueue { [weak self] in
            switch step.kind {
            case .read: await self?.change(step, to: .unread)
            case .unread: await self?.change(step, to: .read)
            case .deleted: await self?.takeBack(step)
            }
        }
    }

    /// Makes the opposite change. The first one may have reached the server.
    private func change(_ step: Step, to kind: ChangeKind) async {
        let keys = step.keys.filter { services.library.message($0) != nil }
        _ = try? await services.changes.add(kind, to: keys)
        step.changes = []
    }

    private func takeBack(_ step: Step) async {
        guard let taken = try? await services.changes.withdraw(step.changes) else { return }
        if taken.count < step.changes.count { cameTooLate = true }
        step.changes = []
        await services.library.reload()
        restoreSelection(of: step)
    }

    /// During Undo, the undo manager takes this as the step for Redo.
    private func offerUndo(of step: Step, _ action: @escaping @MainActor (Step) -> Void) {
        guard let undoManager else { return }
        // A group of its own keeps the step apart from what else happens during the same event.
        undoManager.beginUndoGrouping()
        defer { undoManager.endUndoGrouping() }
        undoManager.registerUndo(withTarget: step) { step in action(step) }
        let count = step.keys.count
        let name: LocalizedStringResource =
            switch step.kind {
            case .read: .Actions.undoMarkRead(count: count)
            case .unread: .Actions.undoMarkUnread(count: count)
            case .deleted: .Actions.undoDelete(count: count)
            }
        undoManager.setActionName(String(localized: name))
    }

    private func enqueue(_ action: @escaping @MainActor () async -> Void) {
        let previous = work
        work = Task {
            await previous?.value
            await action()
        }
    }

    // MARK: - What the server said

    private func follow(_ event: ChangeEvent) {
        switch event {
        case .accepted(let changes):
            // The server cannot restore a message, so nothing can be done with it anymore.
            let deleted = changes.filter { $0.kind == .deleted }
            if deleted.isEmpty { return }
            let ids = Set(deleted.map(\.id))
            let keys = Set(deleted.map(\.message))
            for step in steps {
                if step.kind != .deleted { step.keys.removeAll { keys.contains($0) } }
                if step.keys.isEmpty || !step.changes.isDisjoint(with: ids) { drop(step) }
            }
        case .rejected(let changes):
            let ids = Set(changes.map(\.id))
            for step in steps where !step.changes.isDisjoint(with: ids) { drop(step) }
        case .erased:
            for step in steps { drop(step) }
            question = nil
            cameTooLate = false
        }
    }

    /// Takes a step out of the Edit menu. The others stay.
    private func drop(_ step: Step) {
        undoManager?.removeAllActions(withTarget: step)
        steps.removeAll { $0 === step }
    }

    // MARK: - Selection

    /// Selects the message below the deleted ones or, without one, the message above them.
    private func selectNext(after step: Step) {
        guard let window, !window.selection.isDisjoint(with: step.keys) else { return }
        step.selection = (window.mailbox, window.selection)
        let remaining = window.selection.subtracting(step.keys)
        if !remaining.isEmpty {
            window.selection = remaining
            return
        }
        // The list may still show the messages of the last deletion.
        let deleted = Set(steps.filter { $0.kind == .deleted && $0.isDone }.flatMap(\.keys))
        let list = window.messages.map(\.key)
        let last = list.lastIndex { step.keys.contains($0) } ?? 0
        let next = list.dropFirst(last).first { !deleted.contains($0) } ?? list.prefix(last).last { !deleted.contains($0) }
        window.selection = next.map { [$0] } ?? []
    }

    private func restoreSelection(of step: Step) {
        guard let window, let selection = step.selection, selection.mailbox == window.mailbox else { return }
        // A single message opens, which would mark an unread one as read.
        if selection.keys.count == 1, let key = selection.keys.first,
            services.library.message(key)?.isRead != true
        {
            return
        }
        window.selection = selection.keys
    }
}

extension MainWindowModel {
    /// The messages of the mailbox, also those that a search hides.
    var wholeMailbox: [ListedMessage] { mailbox.map { services.library.messages(in: $0) } ?? [] }

    /// Whether the mailbox has the commands for all of its messages.
    var hasMailboxActions: Bool { mailbox?.kind == .routine }
}

extension ListedMessage {
    var canBeMarkedRead: Bool { isRead != true }
    /// A message that this inbox sent always counts as read.
    var canBeMarkedUnread: Bool { isRead != false && !isSent }
}
