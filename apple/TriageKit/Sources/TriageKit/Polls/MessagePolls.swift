import ClassApp
import Foundation
import Observation

/// The polls of one message, as one inbox sees them.
///
/// An answer is final. It is sent once, never by itself, and never from the queue of changes. After an
/// error, the polls are read again: the answer may have arrived. When that fails too, no other answer is
/// possible until the polls were loaded.
@MainActor @Observable
public final class MessagePolls {
    public enum AnswerProblem: Equatable, Sendable {
        /// The server did not get the answer, or did not take it.
        case notSent(SyncProblem)
        /// Nobody knows whether the answer arrived.
        case unconfirmed
    }

    public let key: MessageKey
    /// Nil when the polls are not on this device.
    public private(set) var polls: [Poll]?
    public private(set) var isLoading = false
    /// An answer is on its way.
    public private(set) var isAnswering = false
    /// Why the last load failed.
    public private(set) var problem: SyncProblem?
    /// What happened to the last answer, or nil when it was recorded.
    public private(set) var answerProblem: AnswerProblem?
    /// Whether the polls are what the server had when the message was opened, or later.
    private var isCurrent = false

    @ObservationIgnored private let context: OnlineContext
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var isClosed = false

    init(key: MessageKey, context: OnlineContext) {
        self.key = key
        self.context = context
    }

    public var isOnline: Bool { context.isOnline }

    /// Whether an answer can be sent now.
    public var canAnswer: Bool {
        isCurrent && !isLoading && !isAnswering && answerProblem != .unconfirmed && isOnline
            && context.account.client != nil
    }

    /// Whether this option of a poll can be sent as an answer now.
    public func canAnswer(_ poll: Poll, with optionID: Int) -> Bool {
        canAnswer && poll.canChoose(optionID) && poll.options.contains { $0.id == optionID }
    }

    /// Shows the stored polls, and loads what the server has now. While an answer is on its way, nothing
    /// is loaded: the answer loads the polls at its end.
    public func load() {
        guard task == nil, !isClosed else { return }
        isLoading = true
        isCurrent = false
        task = Task {
            if polls == nil, let stored = try? await context.store.polls(of: key), !isClosed { polls = stored }
            do {
                let loaded = try await fetch()
                await show(loaded)
                answerProblem = nil
            } catch {
                if !isClosed { problem = context.problem(error) }
            }
            isLoading = false
            task = nil
        }
    }

    /// Sends an answer, once. Ask the person first: it cannot be changed.
    public func answer(_ pollID: Int, with optionID: Int) {
        guard let poll = polls?.first(where: { $0.id == pollID }), canAnswer(poll, with: optionID), task == nil
        else { return }
        isAnswering = true
        answerProblem = nil
        // The task belongs to nobody, so that nothing cancels a request that was sent.
        task = Task {
            await send(optionID, to: pollID)
            isAnswering = false
            task = nil
        }
    }

    /// Waits until the polls are loaded and an answer is sent.
    public func waitUntilDone() async { await task?.value }

    func close() {
        isClosed = true
        polls = nil
    }

    private func send(_ optionID: Int, to pollID: Int) async {
        var failure: SyncProblem?
        do {
            try await context.client().votePoll(entityID: key.inboxID, pollID: pollID, optionID: optionID)
        } catch {
            if isClosed { return }
            failure = context.problem(error)
        }
        if failure == .sessionExpired {
            // The server refused the session, so it did not look at the answer.
            answerProblem = .notSent(.sessionExpired)
            isCurrent = false
            return
        }

        var loaded: [Poll]?
        do { loaded = try await fetch() } catch { if !isClosed { _ = context.problem(error) } }
        guard let failure else {
            // The server took the answer, even if its list does not show it yet.
            await show(Self.adding(optionID, to: pollID, in: loaded ?? polls ?? []))
            return
        }
        guard let loaded else {
            answerProblem = .unconfirmed
            isCurrent = false
            return
        }
        await show(loaded)
        let isRecorded = loaded.contains { $0.id == pollID && $0.chosen.contains(optionID) }
        if !isRecorded { answerProblem = .notSent(failure) }
    }

    private func fetch() async throws -> [Poll] {
        try await context.client().polls(entityID: key.inboxID, messageID: key.messageID)
    }

    private func show(_ polls: [Poll]) async {
        if isClosed { return }
        self.polls = polls
        problem = nil
        isCurrent = true
        try? await context.store.save(polls, of: key)
    }

    private static func adding(_ optionID: Int, to pollID: Int, in polls: [Poll]) -> [Poll] {
        polls.map { poll in
            var poll = poll
            if poll.id == pollID, !poll.chosen.contains(optionID) { poll.chosen.append(optionID) }
            return poll
        }
    }
}

/// The polls of the messages that were opened. An answer that is on its way stays known here when the
/// person opens another message.
@MainActor
public final class PollsLibrary {
    private var opened: [MessageKey: MessagePolls] = [:]
    private let context: OnlineContext

    init(context: OnlineContext) { self.context = context }

    public func polls(of key: MessageKey) -> MessagePolls {
        if let polls = opened[key] { return polls }
        let polls = MessagePolls(key: key, context: context)
        opened[key] = polls
        return polls
    }

    /// Forgets every poll, on logout.
    func reset() {
        for polls in opened.values { polls.close() }
        opened = [:]
    }
}

extension Poll {
    /// The deadline as text. The server marks the sender's wall-clock time as UTC, so it is not converted
    /// to the time zone of this device.
    public func deadlineText(locale: Locale = .current) -> String? {
        guard let deadline else { return nil }
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened)
        style.timeZone = .gmt
        style.locale = locale
        return deadline.formatted(style)
    }
}
