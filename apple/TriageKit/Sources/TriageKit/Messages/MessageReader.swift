import ClassApp
import Foundation
import Observation

/// Shows one full message: the stored one at once, and then what the server has now.
///
/// When the message is on the screen, it is marked as read, once per opening. A message that was marked
/// as unread meanwhile stays unread.
@MainActor @Observable
public final class MessageReader {
    public enum Phase: Equatable, Sendable {
        /// No message is open.
        case empty
        case loading
        case shown
        /// The message is not on this device and could not be loaded.
        case unavailable(SyncProblem)
    }

    public private(set) var key: MessageKey?
    public private(set) var phase = Phase.empty
    public private(set) var detail: MessageDetail?
    /// The body of ``detail``.
    public private(set) var body = MessageBody()

    @ObservationIgnored private let store: MailStore
    @ObservationIgnored private let library: MailLibrary
    @ObservationIgnored private let account: AccountSession
    @ObservationIgnored private let changes: ChangeDelivery
    @ObservationIgnored private var task: Task<Void, Never>?

    init(store: MailStore, library: MailLibrary, account: AccountSession, changes: ChangeDelivery) {
        self.store = store
        self.library = library
        self.account = account
        self.changes = changes
    }

    /// The open message as the list has it.
    public var listed: ListedMessage? { key.flatMap(library.message) }

    /// Opens a message, or closes the open one.
    public func open(_ key: MessageKey?) {
        if key == self.key { return }
        self.key = key
        detail = nil
        body = MessageBody()
        load()
    }

    /// Tries again to load a message that is unavailable.
    public func retry() {
        if case .unavailable = phase { load() }
    }

    /// Waits until the message is loaded or unavailable.
    public func waitUntilDone() async { await task?.value }

    private func load() {
        task?.cancel()
        guard let key else {
            phase = .empty
            return
        }
        phase = .loading
        task = Task { await load(key) }
    }

    private func load(_ key: MessageKey) async {
        if let stored = try? await store.detail(of: key) { await show(stored, for: key) }
        if Task.isCancelled { return }
        do {
            guard let client = account.client else { throw SyncProblem.sessionExpired }
            let loaded = try await client.message(id: key.messageID, entityID: key.inboxID)
            try? await store.save(loaded, for: key)
            await show(loaded, for: key)
        } catch {
            if Task.isCancelled { return }
            let problem = SyncProblem(error)
            if problem == .sessionExpired { account.expire() }
            if detail == nil { phase = .unavailable(problem) }
        }
    }

    private func show(_ message: MessageDetail, for key: MessageKey) async {
        // Showing the same message again would lose the selected text.
        if message == detail || Task.isCancelled { return }
        let parsed = await Self.parse(message.body)
        if Task.isCancelled { return }
        let isFirst = detail == nil
        detail = message
        body = parsed
        phase = .shown
        if isFirst, library.message(key)?.isRead != true {
            _ = try? await changes.add(.read, to: [key])
        }
    }

    @concurrent
    private nonisolated static func parse(_ source: String) async -> MessageBody { MessageBody(parsing: source) }
}
