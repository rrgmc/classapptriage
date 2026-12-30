import Testing

@testable import TriageKit

@Suite struct ChangePlanTests {
    /// The batches as text, such as "101 read 1 2".
    private func batches(_ changes: [PendingChange]) -> [String] {
        ChangePlan(changes).batches.map { batch in
            "\(batch.inboxID) \(batch.kind.rawValue) "
                + batch.changes.map { String($0.message.messageID) }.joined(separator: " ")
        }
    }

    @Test func thereIsOneBatchForEachInboxAndKind() {
        let changes = [
            change(1, .read, of: 1), change(2, .deleted, of: 2), change(3, .read, of: 3),
            change(4, .read, of: 1, inbox: secondInbox), change(5, .deleted, of: 4), change(6, .unread, of: 5),
        ]
        #expect(batches(changes) == ["101 read 1 3", "101 deleted 2 4", "102 read 1", "101 unread 5"])
        #expect(batches(changes.reversed()) == batches(changes))
    }

    @Test func onlyTheLastReadStateIsSent() {
        let plan = ChangePlan([
            change(1, .read, of: 1), change(2, .unread, of: 1), change(3, .read, of: 2),
            change(4, .read, of: 1, inbox: secondInbox),
        ])
        #expect(plan.superseded == [1])
        #expect(plan.batches.map { $0.changes.map(\.id) } == [[2], [3], [4]])
    }

    @Test func theChangesOfAMessageKeepTheirOrder() {
        // Message 1 must be read before it is deleted, so it cannot join the first batch.
        let changes = [change(1, .deleted, of: 2), change(2, .read, of: 1), change(3, .deleted, of: 1)]
        #expect(batches(changes) == ["101 deleted 2", "101 read 1", "101 deleted 1"])
        #expect(ChangePlan(changes).superseded.isEmpty)
    }

    @Test func aBatchHasAtMostFiftyMessages() {
        let plan = ChangePlan((1...120).map { change($0, .deleted, of: $0) })
        #expect(plan.batches.map(\.changes.count) == [50, 50, 20])
        #expect(plan.batches.flatMap { $0.changes.map(\.id) } == Array(1...120))
    }
}
