import ClassApp
import Foundation

/// Why the server's messages could not be loaded.
public enum SyncProblem: Error, Equatable, Sendable {
    case noConnection
    case sessionExpired
    /// The words of the server, in the language of the app.
    case server(String)
    /// The answer makes no sense, or the server has a problem.
    case unexpectedAnswer
    /// This device could not store something.
    case storage

    public init(_ error: any Error) {
        switch error {
        case let problem as SyncProblem: self = problem
        case let error as ClassAppError:
            switch error {
            case .network: self = .noConnection
            case .unauthorized: self = .sessionExpired
            case .graphQL(let errors, _):
                let message = errors.map(\.message).filter { !$0.isEmpty }.joined(separator: "\n")
                self = message.isEmpty ? .unexpectedAnswer : .server(message)
            case .httpStatus, .invalidResponse, .decoding, .notFound, .invalidArgument: self = .unexpectedAnswer
            }
        case is StorageError: self = .storage
        default: self = .unexpectedAnswer
        }
    }

    /// Whether every other request would fail in the same way.
    var stopsSync: Bool { [.noConnection, .sessionExpired, .storage].contains(self) }
}

public enum SyncProgress: Equatable, Sendable {
    /// The lists of messages are being loaded.
    case messages
    /// Full messages are being loaded, so that they can be read without a connection.
    case contents(done: Int, of: Int)
}

/// What a sync brought.
public struct SyncReport: Sendable {
    /// The messages that were not stored before.
    public var newMessages: [MessageKey] = []
    /// The inboxes that were loaded for the first time. All their messages are among the new ones.
    public var firstLoadedInboxes: Set<Int> = []
    public var problem: SyncProblem?
    var viewer: Viewer?
}

/// Brings the store up to date with the server.
actor SyncEngine {
    private let store: MailStore
    private let files: FileCache
    private let changes: ChangeDelivery

    /// How many full messages of an inbox one sync fetches ahead. The next syncs fetch the rest, so that
    /// the server does not get hundreds of requests at once.
    static let contentsPerSync = 50

    init(store: MailStore, files: FileCache, changes: ChangeDelivery) {
        self.store = store
        self.files = files
        self.changes = changes
    }

    /// Sends the changes that are due, and then loads the inboxes, their messages and the contents of messages
    /// that the person has read. It throws only when its task is canceled.
    ///
    /// It asks `loadsContents` before each message whose contents it would load, and ends when that is false.
    ///
    /// It can be canceled at any point. What it stored so far stays, and the next run brings the rest.
    func run(
        with client: ClassAppClient, messagesToLoad: Int,
        loadsContents: @Sendable () async -> Bool = { true },
        progress: @Sendable (SyncProgress) async -> Void
    ) async throws -> SyncReport {
        var report = SyncReport()
        do {
            await progress(.messages)
            // The request goes on when this run is canceled, because the server may already have accepted it. Without
            // an answer, the change stays in the queue.
            try await withoutWaitingWhenCanceled { [changes] in try await changes.sendDueChanges(with: client) }
            let viewer = try await client.viewer()
            report.viewer = viewer
            for id in try await store.saveInboxes(viewer.entities) {
                await files.removeFiles(of: .inbox(id))
                await files.removeFiles(of: .moments(inboxID: id))
            }

            for inbox in viewer.entities {
                try await keepingOn(after: &report) { report in
                    try await self.loadMessages(of: inbox.id, with: client, count: messagesToLoad, into: &report)
                }
            }
            try await loadContents(
                of: viewer.entities, with: client, report: &report, while: loadsContents, progress: progress)
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            report.problem = SyncProblem(error)
        }
        return report
    }

    /// Records a problem that concerns only this step, and throws one that also stops the rest.
    private func keepingOn(
        after report: inout SyncReport, _ step: (inout SyncReport) async throws -> Void
    ) async throws {
        do {
            try await step(&report)
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            let problem = SyncProblem(error)
            if problem.stopsSync { throw problem }
            report.problem = report.problem ?? problem
        }
    }

    private func loadMessages(
        of inboxID: Int, with client: ClassAppClient, count: Int, into report: inout SyncReport
    ) async throws {
        let mark = try await store.beginSync()
        let wanted = max(count, try await store.wantedMessages(inboxID: inboxID) ?? 0)
        let page = try await client.recentMessages(entityID: inboxID, max: wanted)
        // The unread messages come second. A message that arrives in between is then unread but not
        // listed. The other way around, it would be listed and taken for a read one.
        let unread = try await unreadMessages(of: inboxID, with: client, max: max(wanted, 500))
        let isFirst = try await store.inboxes().first { $0.inbox.id == inboxID }?.lastSync == nil
        let result = try await store.save(
            LoadedMessages(messages: page.messages, hasMore: page.pageInfo.hasNextPage, unread: unread),
            inboxID: inboxID, since: mark)
        report.newMessages += result.added.map { MessageKey(inboxID: inboxID, messageID: $0) }
        if isFirst { report.firstLoadedInboxes.insert(inboxID) }
        for id in result.removed {
            await files.removeFiles(of: .message(MessageKey(inboxID: inboxID, messageID: id)))
        }
    }

    /// Nil when only this list could not be loaded. The messages are then still shown.
    private func unreadMessages(
        of inboxID: Int, with client: ClassAppClient, max: Int
    ) async throws -> UnreadLookup? {
        do {
            let page = try await client.recentMessages(entityID: inboxID, max: max, folder: .unread)
            let last = page.pageInfo.hasNextPage ? page.messages.last : nil
            return UnreadLookup(ids: Set(page.messages.map(\.id)), oldest: last.flatMap { $0.sentAt ?? $0.created })
        } catch let error as ClassAppError {
            if SyncProblem(error).stopsSync { throw error }
            return nil
        }
    }

    private func loadContents(
        of inboxes: [ViewerEntity], with client: ClassAppClient, report: inout SyncReport,
        while loadsContents: () async -> Bool, progress: (SyncProgress) async -> Void
    ) async throws {
        guard await loadsContents() else { return }
        var keys: [MessageKey] = []
        for inbox in inboxes {
            keys += try await store.messagesToFetchAhead(inboxID: inbox.id, limit: Self.contentsPerSync)
        }
        if keys.isEmpty { return }
        // One at a time, so that the server hardly notices it.
        for (done, key) in keys.enumerated() {
            guard await loadsContents() else { break }
            await progress(.contents(done: done, of: keys.count))
            try await keepingOn(after: &report) { _ in
                let detail = try await client.message(id: key.messageID, entityID: key.inboxID)
                try await self.store.save(detail, for: key, announcing: false)
            }
        }
        await store.announce()
    }
}

/// Does `work`. When the caller is canceled, this cancels `work` too, and throws without waiting for its end.
private func withoutWaitingWhenCanceled(_ work: @escaping @Sendable () async throws -> Void) async throws {
    let (ends, continuation) = AsyncStream.makeStream(of: Result<Void, any Error>.self)
    let task = Task {
        do {
            try await work()
            continuation.yield(.success(()))
        } catch {
            continuation.yield(.failure(error))
        }
    }
    defer { task.cancel() }
    for await end in ends { return try end.get() }
    throw CancellationError()
}
