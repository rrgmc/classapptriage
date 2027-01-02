import ClassApp
import Foundation
import Observation

/// Changes that the server did not accept. They are no longer in the queue.
public struct RejectedChanges: Equatable, Sendable {
    public var count: Int
    /// The words of the server, in the language of the app. They can be empty.
    public var message: String
}

/// What happened to changes that were waiting.
public enum ChangeEvent: Sendable {
    case accepted([PendingChange])
    case rejected([PendingChange])
    /// The account and its changes were deleted.
    case erased
}

/// Takes the person's changes and brings them to the server.
///
/// A change is sent soon after it was made, a deletion when its hold ends, and everything that is due
/// before each sync. Changes that cannot be sent stay in the store, also after a restart.
@MainActor @Observable
public final class ChangeDelivery {
    /// How long a deletion waits before it is sent. The server cannot restore a message.
    public static let deletionHold: TimeInterval = 30
    /// Changes that follow each other quickly go into one request.
    static let joiningTime: TimeInterval = 1
    /// How long to wait after the first failure, the second one, and so on.
    static let retryTimes: [TimeInterval] = [30, 60, 120, 300, 900]

    /// Why the last changes could not be sent, or nil when nothing is wrong.
    public private(set) var problem: SyncProblem?
    /// The changes that the server rejected since the last ``dismissRejection()``.
    public private(set) var rejection: RejectedChanges?

    @ObservationIgnored private let store: MailStore
    @ObservationIgnored private let account: AccountSession
    @ObservationIgnored private let clock: any AppClock
    @ObservationIgnored private weak var sync: SyncController?
    @ObservationIgnored private var observers: [(ChangeEvent) -> Void] = []

    /// Waits for the time of the next change.
    @ObservationIgnored private var timer: Task<Void, Never>?
    /// The run that sends changes now. There is never more than one.
    @ObservationIgnored private var run: Task<Void, any Error>?
    /// The changes of the request that is under way.
    @ObservationIgnored private(set) var inFlight: Set<PendingChange.ID> = []
    /// Changes that the person took back. The current run may still have them in its plan.
    @ObservationIgnored private var withdrawn: Set<PendingChange.ID> = []
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var retryDate = Date.distantPast

    init(store: MailStore, account: AccountSession, clock: any AppClock) {
        self.store = store
        self.account = account
        self.clock = clock
    }

    /// Runs `action` whenever something happened to changes.
    public func onEvent(_ action: @escaping (ChangeEvent) -> Void) { observers.append(action) }

    public func dismissRejection() { rejection = nil }

    // MARK: - The person's changes

    /// Changes messages. They look changed at once. The result has no entry for a message whose last
    /// change is the same.
    @discardableResult
    public func add(_ kind: ChangeKind, to messages: [MessageKey]) async throws -> [PendingChange] {
        let hold = kind == .deleted ? Self.deletionHold : 0
        // The person is there, so a server that did not answer gets another try now.
        retryDate = .distantPast
        return try await store.add(kind, to: messages, sendAfter: clock.now.addingTimeInterval(hold))
    }

    /// Takes changes back that were not sent, and returns their ids.
    ///
    /// When they are being sent, it waits for the answer. Without one, they can still be taken back.
    public func withdraw(_ ids: Set<PendingChange.ID>) async throws -> Set<PendingChange.ID> {
        while !inFlight.isDisjoint(with: ids), let run { _ = await run.result }
        // No `await` between the check above and this line, so that no request can start in between.
        withdrawn.formUnion(ids)
        return try await store.remove(Array(ids))
    }

    // MARK: - When to send

    /// Follows the queue, the connection and the session.
    func start(_ sync: SyncController) async {
        self.sync = sync
        let updates = await store.updates()
        Task { [weak self] in
            for await _ in updates { self?.setTimer() }
        }
        let account = account
        Task { [weak self] in
            for await _ in observedValues({ [sync.isOnline, account.client != nil] }) { self?.setTimer() }
        }
    }

    /// Without a connection or a session there is no timer. A sync follows when they are back.
    private func setTimer() {
        timer?.cancel()
        timer = nil
        guard account.client != nil, sync?.isOnline == true else { return }
        timer = Task { [weak self] in await self?.sendWhenDue() }
    }

    private func sendWhenDue() async {
        guard let next = try? await store.waitingChanges().map(\.sendAfter).min() else { return }
        do {
            try await clock.sleep(until: max(next.addingTimeInterval(Self.joiningTime), retryDate))
        } catch {
            return
        }
        guard !Task.isCancelled, let client = account.client else { return }
        do {
            try await sendDueChanges(with: client)
            // Nobody knew yet that the server can be reached again.
            if sync?.problem == .noConnection { sync?.sync() }
        } catch {
            if problem == .sessionExpired, account.client === client { account.expire() }
        }
    }

    /// Waits until the server has everything that waits, also the deletions that are still held. It is for an app
    /// that the system may stop soon, and returns when a change cannot be sent now. That one stays in the store.
    ///
    /// Canceling the caller ends the waiting, and not a request that is under way.
    public func sendWaitingChanges() async {
        while let client = account.client, sync?.isOnline == true,
            let next = try? await store.waitingChanges().map(\.sendAfter).min()
        {
            do {
                // The timer may wake up at the same time. The runs follow each other, so nothing is sent twice.
                try await clock.sleep(until: next.addingTimeInterval(Self.joiningTime))
                try await sendDueChanges(with: client)
            } catch {
                if problem == .sessionExpired, account.client === client { account.expire() }
                return
            }
            if problem != nil { return }
        }
    }

    /// Cancels the request that is under way. Use it only when the account is deleted.
    func stop() async {
        timer?.cancel()
        while let run {
            run.cancel()
            _ = await run.result
        }
        problem = nil
        rejection = nil
        failures = 0
        retryDate = .distantPast
        tell(.erased)
    }

    // MARK: - Sending

    /// Sends the changes whose time has come. It throws only an error that would also stop a sync, such
    /// as an expired session or no connection.
    ///
    /// Canceling the caller does not cancel the request, because the server may already have accepted it.
    func sendDueChanges(with client: ClassAppClient) async throws {
        while let run { _ = await run.result }
        try Task.checkCancellation()
        let task = Task {
            // The task ends this itself: somebody who waits for it must not find it again.
            defer {
                inFlight = []
                run = nil
            }
            try await sendAll(with: client)
        }
        run = task
        try await task.value
    }

    private func sendAll(with client: ClassAppClient) async throws {
        do {
            let now = clock.now
            let due = try await store.waitingChanges().filter { $0.sendAfter <= now && !withdrawn.contains($0.id) }
            let plan = ChangePlan(due)
            if !plan.superseded.isEmpty { try await store.remove(plan.superseded) }
            for batch in plan.batches {
                if let answer = try await send(batch, with: client) {
                    try await findRejected(in: batch, answer, with: client)
                }
            }
            problem = nil
            failures = 0
            retryDate = .distantPast
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            let problem = SyncProblem(error)
            self.problem = problem
            retryDate = clock.now.addingTimeInterval(Self.retryTimes[min(failures, Self.retryTimes.count - 1)])
            failures += 1
            setTimer()
            if problem.stopsSync { throw problem }
        }
    }

    /// Sends one request. It returns the words of the server when it rejected the changes, and throws when
    /// they can be sent again later.
    private func send(_ batch: ChangePlan.Batch, with client: ClassAppClient) async throws -> String? {
        let changes = batch.changes.filter { !withdrawn.contains($0.id) }
        if changes.isEmpty { return nil }
        let ids = changes.map(\.id)
        inFlight = Set(ids)
        defer { inFlight = [] }
        do {
            try await client.setMessagesStatus(
                entityID: batch.inboxID, ids: changes.map(\.message.messageID), status: batch.kind.status)
        } catch ClassAppError.graphQL(let errors, _) {
            return errors.map(\.message).filter { !$0.isEmpty }.joined(separator: "\n")
        }
        try await store.markSent(ids)
        tell(.accepted(changes))
        return nil
    }

    /// Finds the change that made the server reject a batch, and sends the others.
    ///
    /// When it also rejects both halves, the reason is not a single message. All of them are then given
    /// up, so that the server does not get a request for each.
    private func findRejected(
        in batch: ChangePlan.Batch, _ answer: String, with client: ClassAppClient
    ) async throws {
        var batch = batch
        var answer = answer
        while batch.changes.count > 1 {
            var first = batch
            var second = batch
            first.changes = Array(batch.changes.prefix(batch.changes.count / 2))
            second.changes = Array(batch.changes.dropFirst(batch.changes.count / 2))
            let firstAnswer = try await send(first, with: client)
            let secondAnswer = try await send(second, with: client)
            switch (firstAnswer, secondAnswer) {
            case (nil, nil): return
            case (let new?, nil): (batch, answer) = (first, new)
            case (nil, let new?): (batch, answer) = (second, new)
            case (_?, _?): return try await reject(batch.changes, answer)
            }
        }
        try await reject(batch.changes, answer)
    }

    private func reject(_ changes: [PendingChange], _ message: String) async throws {
        // One that the person took back in the meantime is not among the removed ones.
        let removed = try await store.remove(changes.map(\.id))
        if removed.isEmpty { return }
        rejection = RejectedChanges(count: (rejection?.count ?? 0) + removed.count, message: message)
        tell(.rejected(changes.filter { removed.contains($0.id) }))
    }

    private func tell(_ event: ChangeEvent) {
        for observer in observers { observer(event) }
    }
}

extension ChangeKind {
    fileprivate var status: MessageStatus {
        switch self {
        case .read: .read
        case .unread: .unread
        case .deleted: .deleted
        }
    }
}
