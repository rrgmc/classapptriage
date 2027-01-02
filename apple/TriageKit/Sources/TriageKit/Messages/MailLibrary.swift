import ClassAppTriage
import Foundation
import Observation

/// The stored inboxes as the screens show them: with the waiting changes, and split by the rules. It
/// follows the store and the rules by itself.
@MainActor @Observable
public final class MailLibrary {
    public private(set) var inboxes: [InboxContents] = []
    /// False until the stored messages were read for the first time.
    public private(set) var isLoaded = false
    /// How many messages have changes that the server did not get yet.
    public private(set) var waitingChanges = 0

    @ObservationIgnored private var lastRequest = 0
    @ObservationIgnored private var lastShown = 0
    @ObservationIgnored private var observers: [() -> Void] = []
    @ObservationIgnored private let store: MailStore
    @ObservationIgnored private let rules: RulesStore

    init(store: MailStore, rules: RulesStore) {
        self.store = store
        self.rules = rules
    }

    /// Runs `action` each time the stored messages were read, before a screen shows them. What is selected depends on
    /// them. A view must not choose it, because SwiftUI can lose a change that is made while it updates the screen.
    public func afterReload(_ action: @escaping () -> Void) { observers.append(action) }

    func start() async {
        let updates = await store.updates()
        await reload()
        let rules = rules
        Task { [weak self] in
            for await _ in updates { await self?.reload() }
        }
        Task { [weak self] in
            for await _ in observedValues({ rules.config }) { await self?.reload() }
        }
    }

    /// Reads the store again. Call it only where the result is needed at once.
    public func reload() async {
        lastRequest += 1
        let request = lastRequest
        let rules = rules.config
        guard let stored = try? await store.inboxes() else { return }
        let split = await Self.split(stored, by: rules)
        // A later request may have finished first.
        guard request > lastShown else { return }
        lastShown = request
        inboxes = split
        waitingChanges = stored.reduce(0) { $0 + Set($1.changes.filter { !$0.isSent }.map(\.message)).count }
        isLoaded = true
        for observer in observers { observer() }
    }

    @concurrent
    private nonisolated static func split(_ stored: [StoredInbox], by rules: TriageConfig) async -> [InboxContents] {
        stored.map { InboxContents($0, rules: rules) }
    }

    public func inbox(_ id: Int) -> InboxContents? { inboxes.first { $0.id == id } }

    public func messages(in mailbox: Mailbox) -> [ListedMessage] {
        inbox(mailbox.inboxID)?.messages(in: mailbox.kind) ?? []
    }

    public func message(_ key: MessageKey) -> ListedMessage? {
        guard let inbox = inbox(key.inboxID) else { return nil }
        return inbox.important.first { $0.key == key } ?? inbox.routine.first { $0.key == key }
    }
}
