import ClassApp
import Foundation
import InventedClassApp
import Testing
import TriageKit

@testable import ClassAppTriageiOS

/// Polls in an open message. What an answer does is tested in `TriageKit`.
@MainActor @Suite(.serialized)
struct PollsTests {
    private let app = TestApp()
    private var screen: MainScreenModel { app.model.screen }

    /// How often the app sent an answer.
    private var answers: Int { app.server.operations.count { $0 == vote } }
    private let vote = "createSurveyResult"

    @Test func aPollIsLoadedWithItsMessageAndAnsweredOnce() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        screen.open(key(1003))
        let polls = app.model.services.polls.polls(of: key(1003))
        // The view loads them.
        try await until { polls.canAnswer }
        #expect(answers == 0)
        polls.answer(601, with: 6012)
        try await until { polls.polls?.first?.chosen == [6012] && !polls.isAnswering }
        #expect(polls.answerProblem == nil && answers == 1)
        // It is final.
        polls.answer(601, with: 6011)
        await polls.waitUntilDone()
        #expect(answers == 1)
        window.close()
        app.remove()
    }

    @Test func anAnswerThatDidNotArriveIsNotSentAgainByItself() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        screen.open(key(1003))
        let polls = app.model.services.polls.polls(of: key(1003))
        try await until { polls.canAnswer }
        app.server.behavior.unreachableOperations = [vote]
        polls.answer(601, with: 6012)
        try await until { polls.answerProblem != nil && !polls.isAnswering }
        let sent = answers
        app.server.behavior.unreachableOperations = []

        // A sync, and opening the message again, load the poll and send nothing.
        app.model.services.sync.sync()
        await app.sync()
        screen.reading?.key = nil
        try await until { window.message == nil && window.list != nil }
        // iOS 17 opens nothing while the message still moves out.
        try await Task.sleep(for: .seconds(1))
        screen.open(key(1003))
        try await until { window.message != nil }
        await polls.waitUntilDone()
        #expect(answers == sent)
        let recorded = app.server.content { content in content.messages.first { $0.id == 1003 }?.polls.first?.chosen }
        #expect(recorded == [])
        window.close()
        app.remove()
    }
}
