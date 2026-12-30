import ClassApp
import Foundation
import Testing

@testable import TriageKit

@Suite struct ReadStateTests {
    @Test func theServersUnreadFolderDecides() {
        #expect(readState(of: message(1), inboxID: 100, unread: true) == false)
        #expect(readState(of: message(1), inboxID: 100, unread: false) == true)
        #expect(readState(of: message(1), inboxID: 100, unread: nil) == nil)
    }

    @Test func theStatusFieldsOfAMessageSayNothing() {
        var shared = message(1)
        shared.statusText = "READ"
        shared.status = 2
        shared.unread = false
        #expect(readState(of: shared, inboxID: 100, unread: true) == false)
        #expect(readState(of: shared, inboxID: 100, unread: nil) == nil)
    }

    @Test func aMessageFromThisInboxIsRead() {
        #expect(readState(of: message(1, sender: 100), inboxID: 100, unread: nil) == true)
        #expect(readState(of: message(1, sender: 100), inboxID: 100, unread: true) == true)
        #expect(readState(of: message(1, sender: 0), inboxID: 0, unread: true) == false)
    }

    @Test func thePersonsChangeWins() {
        #expect(readState(of: message(1), inboxID: 100, unread: true, change: .read) == true)
        #expect(readState(of: message(1), inboxID: 100, unread: false, change: .unread) == false)
        #expect(readState(of: message(1, sender: 100), inboxID: 100, unread: nil, change: .unread) == false)
        #expect(readState(of: message(1), inboxID: 100, unread: true, change: .deleted) == false)
    }

    @Test func messagesOlderThanTheLookupAreUnknown() {
        let now = Date()
        let lookup = UnreadLookup(ids: [1], oldest: now.addingTimeInterval(-100))
        #expect(lookup.isUnread(message(1, sent: now.addingTimeInterval(-500))) == true)
        #expect(lookup.isUnread(message(2, sent: now)) == false)
        #expect(lookup.isUnread(message(3, sent: now.addingTimeInterval(-200))) == nil)
        #expect(lookup.isUnread(message(4)) == nil)
        #expect(UnreadLookup(ids: [1]).isUnread(message(4)) == false)
    }
}

@Suite struct ChangeMergeTests {
    private let stored = [1, 2, 3].map { StoredMessage(message: message($0), unread: $0 != 2) }

    private func states(_ changes: [PendingChange]) -> [Int: Bool?] {
        Dictionary(
            uniqueKeysWithValues: merge(stored, with: changes, inboxID: firstInbox).map { ($0.message.id, $0.isRead) })
    }

    @Test func withoutChangesTheServerDecides() {
        #expect(states([]) == [1: false, 2: true, 3: false])
    }

    @Test func aWaitingChangeWinsOverTheServer() {
        #expect(states([change(1, .read, of: 1), change(2, .unread, of: 2)]) == [1: true, 2: false, 3: false])
    }

    @Test func aDeletedMessageIsLeftOut() {
        #expect(states([change(1, .deleted, of: 1)]) == [2: true, 3: false])
        // Reading it afterward does not bring it back.
        #expect(states([change(1, .deleted, of: 1), change(2, .read, of: 1)]) == [2: true, 3: false])
    }

    @Test func theLastChangeOfAMessageWinsInAnyOrder() {
        let changes = [change(1, .read, of: 1), change(5, .unread, of: 1), change(3, .read, of: 1)]
        #expect(states(changes)[1] == false)
        #expect(states(changes.reversed())[1] == false)
    }

    @Test func aChangeOfAnotherInboxOrMessageHasNoEffect() {
        #expect(
            states([change(1, .deleted, of: 1, inbox: secondInbox), change(2, .read, of: 99)])
                == [1: false, 2: true, 3: false])
    }

    @Test func aSentChangeCountsUntilASyncConfirmsIt() {
        #expect(states([change(1, .read, of: 1, isSent: true)])[1] == true)
    }
}
