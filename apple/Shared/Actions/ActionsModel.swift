import Foundation
import Observation
import TriageKit

/// The screen whose messages the commands change. Each app has its own.
protocol ActionsScreen: AnyObject {
    var inbox: InboxContents? { get }
    /// The messages that the list shows, in its order.
    var messages: [ListedMessage] { get }
    /// The messages of the mailbox, also those that a search hides.
    var wholeMailbox: [ListedMessage] { get }

    /// Takes messages out of the selection just before they are deleted. `hidden` also has those of earlier
    /// deletions, which the list may still show. The result brings the selection back after Undo.
    func deselect(_ deleted: [MessageKey], hidden: Set<MessageKey>) -> (() -> Void)?
}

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

    /// A deletion that Undo can still take back.
    struct HeldDeletion: Equatable, Identifiable {
        let id: UUID
        /// How many messages it deletes.
        var count: Int
    }

    /// One command, for Undo and Redo.
    private final class Step {
        let id = UUID()
        let kind: ChangeKind
        var keys: [MessageKey]
        /// The changes in the queue. Empty after Undo.
        var changes: Set<PendingChange.ID> = []
        var isDone = false
        /// Selects what was selected before a deletion, when the deletion changed it.
        var restoreSelection: (() -> Void)?

        init(kind: ChangeKind, keys: [MessageKey]) {
            self.kind = kind
            self.keys = keys
        }
    }

    var question: DeleteAllQuestion?
    /// Set when Undo came too late, because the server already had the deletion.
    var cameTooLate = false
    /// The last deletion that the server does not have yet, for an app without an Edit menu. After Undo, it is the
    /// one before.
    private(set) var heldDeletion: HeldDeletion?

    /// The window's undo manager.
    @ObservationIgnored weak var undoManager: UndoManager?
    @ObservationIgnored weak var screen: (any ActionsScreen)?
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
        guard let screen, let inbox = screen.inbox, !screen.wholeMailbox.isEmpty else { return }
        let keys = screen.wholeMailbox.map(\.key)
        question = DeleteAllQuestion(
            keys: keys, hasMore: inbox.hasMore, includesHidden: !Set(keys).isSubset(of: screen.messages.map(\.key)))
    }

    /// Deletes the messages of the question, without those that are gone by now.
    func deleteAll(_ question: DeleteAllQuestion) {
        delete(question.keys.filter { services.library.message($0) != nil })
    }

    // MARK: - Steps

    private func carryOut(_ step: Step) {
        cameTooLate = false
        // Without an undo manager, only a deletion can be taken back.
        if undoManager != nil || step.kind == .deleted { steps.append(step) }
        apply(step)
    }

    private func apply(_ step: Step) {
        step.isDone = true
        if step.kind == .deleted { deselect(step) }
        showHeldDeletion()
        offerUndo(of: step) { [weak self] in self?.undo($0) }
        let changes = services.changes
        enqueue { step.changes = Set((try? await changes.add(step.kind, to: step.keys))?.map(\.id) ?? []) }
    }

    private func undo(_ step: Step) {
        step.isDone = false
        showHeldDeletion()
        offerUndo(of: step) { [weak self] in self?.apply($0) }
        enqueue { [weak self] in
            switch step.kind {
            case .read: await self?.change(step, to: .unread)
            case .unread: await self?.change(step, to: .read)
            case .deleted: await self?.takeBack(step)
            }
        }
    }

    /// Takes ``heldDeletion`` back. There is no Redo for it.
    func undoDeletion() {
        guard let step = heldStep else { return }
        drop(step)
        enqueue { [weak self] in await self?.takeBack(step) }
    }

    /// Stops offering to take deletions back. They are sent as usual.
    func forgetDeletions() {
        for step in steps where step.kind == .deleted { drop(step) }
    }

    private var heldStep: Step? { steps.last { $0.kind == .deleted && $0.isDone } }

    private func showHeldDeletion() {
        heldDeletion = heldStep.map { HeldDeletion(id: $0.id, count: $0.keys.count) }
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
        step.restoreSelection?()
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
        showHeldDeletion()
    }

    private func deselect(_ step: Step) {
        // The list may still show the messages of the last deletion.
        let hidden = Set(steps.filter { $0.kind == .deleted && $0.isDone }.flatMap(\.keys))
        if let restore = screen?.deselect(step.keys, hidden: hidden) { step.restoreSelection = restore }
    }
}

extension ListedMessage {
    var canBeMarkedRead: Bool { isRead != true }
    /// A message that this inbox sent always counts as read.
    var canBeMarkedUnread: Bool { isRead != false && !isSent }
}
