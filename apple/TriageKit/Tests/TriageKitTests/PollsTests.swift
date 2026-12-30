import ClassApp
import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

@MainActor
struct PollsTests {
    private let workspace = Workspace()
    private let server = InventedServer.quick()
    private let tokens = MemoryTokenStore(InventedServer.signedIn)
    private let vote = "createSurveyResult"
    private let list = "MessageSurveyResultsEntityQuery"

    private func start() async -> TriageServices {
        let services = workspace.services(server, tokenStore: tokens)
        await services.startAndSync()
        return services
    }

    private func polls(_ message: Int, _ services: TriageServices) async -> MessagePolls {
        let polls = services.polls.polls(of: key(message))
        polls.load()
        await polls.waitUntilDone()
        return polls
    }

    private func answer(_ polls: MessagePolls, _ option: Int = 6011) async {
        polls.answer(601, with: option)
        await polls.waitUntilDone()
    }

    private var votes: Int { server.operations.count { $0 == vote } }
    private func chosen(_ poll: Int = 601) -> [Int] {
        server.content { $0.messages.flatMap(\.polls).first { $0.id == poll }?.chosen ?? [] }
    }

    // MARK: - What a poll shows

    @Test func anOpenPollTakesAnAnswer() async throws {
        let polls = await polls(1003, await start())
        let poll = try #require(polls.polls?.first)
        #expect(poll.isOpen && poll.chosen.isEmpty)
        #expect(polls.canAnswer(poll, with: 6011))
        #expect(!polls.canAnswer(poll, with: 9999))
    }

    @Test func closedAndDeletedPollsTakeNone() async throws {
        let polls = await polls(1009, await start())
        let closed = try #require(polls.polls?.first { $0.id == 603 })
        let deleted = try #require(polls.polls?.first { $0.id == 604 })
        #expect(closed.expired && closed.chosen == [6032])
        #expect(deleted.deleted)
        #expect(!polls.canAnswer(closed, with: 6031))
        #expect(!polls.canAnswer(deleted, with: 6041))
        polls.answer(604, with: 6041)
        await polls.waitUntilDone()
        #expect(votes == 0)
    }

    @Test func aPollWithSeveralChoicesTakesTheRest() async throws {
        let polls = await polls(1008, await start())
        #expect(polls.polls?.first?.remaining == 1)
        polls.answer(602, with: 6022)
        await polls.waitUntilDone()
        let poll = try #require(polls.polls?.first)
        #expect(poll.chosen == [6021, 6022])
        #expect(!polls.canAnswer(poll, with: 6023))
    }

    @Test func theDeadlineIsNotConvertedToTheTimeZone() {
        // 6 pm on the clock of the sender.
        let date = Date(timeIntervalSince1970: 1_798_740_000)
        let poll = Poll(id: 1, name: "", options: [], deadline: date)
        let text = poll.deadlineText(locale: Locale(identifier: "pt_BR")) ?? ""
        #expect(text.contains("18:00"))
        #expect(text.contains("31"))
        #expect(Poll(id: 1, name: "", options: []).deadlineText() == nil)
    }

    // MARK: - Answering

    @Test func anAnswerIsRecorded() async throws {
        let services = await start()
        let polls = await polls(1003, services)
        polls.answer(601, with: 6012)
        #expect(polls.isAnswering && !polls.canAnswer)
        await polls.waitUntilDone()
        #expect(polls.polls?.first?.chosen == [6012])
        #expect(polls.answerProblem == nil)
        #expect(chosen() == [6012])
        #expect(try await services.store.polls(of: key(1003))?.first?.chosen == [6012])

        await answer(polls)
        #expect(votes == 1)
    }

    @Test func aRefusedAnswerCanBeSentAgainByThePerson() async throws {
        let polls = await polls(1003, await start())
        server.behavior.rejectsChanges = true
        await answer(polls)
        #expect(polls.answerProblem == .notSent(.server("Rejeitado pelo servidor inventado")))
        #expect(polls.polls?.first?.chosen == [])
        #expect(polls.canAnswer)
        #expect(votes == 1)
    }

    @Test func aLostReplyCountsAsRecordedWhenTheServerHasTheAnswer() async throws {
        let polls = await polls(1003, await start())
        server.behavior.lostAnswers = [vote]
        await answer(polls)
        #expect(polls.answerProblem == nil)
        #expect(polls.polls?.first?.chosen == [6011])
        #expect(votes == 1)
    }

    @Test func anAnswerThatNeverArrivedIsNotSent() async throws {
        let polls = await polls(1003, await start())
        server.behavior.unreachableOperations = [vote]
        await answer(polls)
        #expect(polls.answerProblem == .notSent(.noConnection))
        #expect(polls.canAnswer)
        #expect(chosen() == [])
    }

    @Test func anUnknownAnswerBlocksAnotherOneUntilThePollIsLoaded() async throws {
        let services = await start()
        let polls = await polls(1003, services)
        server.behavior.lostAnswers = [vote]
        server.behavior.unreachableOperations = [list]
        await answer(polls)
        #expect(polls.answerProblem == .unconfirmed)
        #expect(!polls.canAnswer)
        #expect(polls.polls?.first?.chosen == [])

        // Neither another answer, nor a load that fails, nor opening the message again ends this.
        await answer(polls, 6012)
        polls.load()
        await polls.waitUntilDone()
        #expect(polls.answerProblem == .unconfirmed && !polls.canAnswer)
        #expect(services.polls.polls(of: key(1003)) === polls)
        #expect(votes == 1)

        server.behavior.unreachableOperations = []
        polls.load()
        await polls.waitUntilDone()
        #expect(polls.answerProblem == nil)
        #expect(polls.polls?.first?.chosen == [6011])
        #expect(votes == 1)
    }

    @Test func aRecordedAnswerShowsAlsoWhenThePollCannotBeLoaded() async throws {
        let polls = await polls(1003, await start())
        server.behavior.unreachableOperations = [list]
        await answer(polls)
        #expect(polls.answerProblem == nil)
        #expect(polls.polls?.first?.chosen == [6011])
    }

    @Test func loadingWaitsForAnAnswerOnItsWay() async throws {
        let services = await start()
        let polls = await polls(1003, services)
        server.behavior.delay = .milliseconds(50)
        polls.answer(601, with: 6011)
        // The person opens another message and comes back.
        services.polls.polls(of: key(1003)).load()
        #expect(!polls.isLoading && polls.isAnswering)
        await polls.waitUntilDone()
        #expect(polls.polls?.first?.chosen == [6011])
        #expect(votes == 1)
    }

    @Test func anExpiredSessionTakesNoAnswer() async throws {
        let services = await start()
        let polls = await polls(1003, services)
        server.behavior.isSessionExpired = true
        await answer(polls)
        #expect(polls.answerProblem == .notSent(.sessionExpired))
        #expect(services.account.state == .expired)
        #expect(!polls.canAnswer)
        #expect(polls.polls != nil)
    }

    // MARK: - Without a connection

    @Test func aStoredPollIsShownButTakesNoAnswer() async throws {
        _ = await polls(1003, await start())
        server.behavior.isOffline = true
        let later = workspace.services(server, tokenStore: tokens)
        await later.startAndSync()
        let polls = await polls(1003, later)
        #expect(polls.polls?.first?.id == 601)
        #expect(polls.problem == .noConnection)
        #expect(!polls.canAnswer)
        await answer(polls)
        #expect(votes == 0)
        #expect(try await later.store.waitingChanges().isEmpty)

        // It works again after the connection came back and the poll was loaded.
        server.behavior.isOffline = false
        for _ in 0..<500 where !later.sync.isOnline { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!polls.canAnswer)
        polls.load()
        await polls.waitUntilDone()
        #expect(polls.canAnswer)
    }

    @Test func aPollThatWasNeverLoadedIsMissing() async throws {
        let services = await start()
        server.behavior.unreachableOperations = [list]
        let polls = await polls(1003, services)
        #expect(polls.polls == nil && polls.problem == .noConnection && !polls.canAnswer)
    }

    @Test func logoutDeletesThePolls() async throws {
        let services = await start()
        let polls = await polls(1003, services)
        try await services.signOut()
        #expect(polls.polls == nil)
        #expect(try await services.store.polls(of: key(1003)) == nil)
    }
}
