import ClassApp
import ClassAppTriage
import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

@Suite struct MessageTests {
    @Test func ages() {
        let now = Date()
        func age(_ hours: Double) -> MessageAge { MessageAge(of: now.addingTimeInterval(-hours * 3600), now: now) }
        #expect(age(-2) == .lessThanAnHour)
        #expect(age(0.9) == .lessThanAnHour)
        #expect(age(1) == .hours(1))
        #expect(age(23.9) == .hours(23))
        #expect(age(24) == .days(1))
        #expect(age(500) == .days(20))
    }

    @Test func unsupportedContent() {
        let message = Message(surveysCount: 1, chargesCount: 2, reportsCount: 1, formsCount: 1, commitmentsCount: 1)
        #expect(UnsupportedContent.of(message) == [.poll, .form, .event, .charge])
        #expect(UnsupportedContent.of(message, showsPolls: true) == [.form, .event, .charge])
        #expect(UnsupportedContent.of(Message()).isEmpty)
    }

    @Test func recipients() {
        let inbox = ViewerEntity(id: 1, fullname: "Inbox")
        var message = MessageDetail(recipientsCount: 5, entity: Entity(id: 2), toEntity: ToEntity(fullname: "Somebody"))
        // The one recipient that the server names is not the reader.
        #expect(MessageRecipients(of: message, inbox: inbox)?.names == "Inbox")
        #expect(MessageRecipients(of: message, inbox: inbox)?.others == 4)
        message.tags = [Tag(name: "A"), Tag(name: "B")]
        #expect(MessageRecipients(of: message, inbox: inbox)?.names == "A, B")
        #expect(MessageRecipients(of: message, inbox: inbox)?.others == 0)
        message.entity = Entity(id: 1)
        #expect(MessageRecipients(of: message, inbox: inbox)?.names == "Somebody")
        message.toEntity = nil
        #expect(MessageRecipients(of: message, inbox: inbox) == nil)
    }

    @Test func initialsOfNames() {
        #expect(initials(of: "Prof. Clara Exemplo") == "PE")
        #expect(initials(of: "Ana") == "A")
        #expect(initials(of: "(x) - ") == "?")
        #expect(initials(of: "") == "?")
    }

    @Test func theListShowsThePictureOfTheSender() {
        func listed(_ picture: Picture?, inbox: Int) -> ListedMessage {
            let sender = Entity(id: 7, fullname: "Prof. Clara Exemplo", picture: picture)
            return ListedMessage(
                key: MessageKey(inboxID: inbox, messageID: 1), message: Message(id: 1, entity: sender), isRead: true,
                triage: TriageResult(category: .important, rule: nil), hasDetail: false)
        }
        let picture = Picture(uri: "https://files.example.com/person.png")
        #expect(listed(picture, inbox: 1).picture?.url.absoluteString == picture.uri)
        #expect(listed(nil, inbox: 1).picture == nil)
        // It would be the picture of the inbox itself, beside the name of the receiver.
        #expect(listed(picture, inbox: 7).picture == nil)
    }

    @Test func fileNames() {
        func name(_ name: String) -> String {
            RemoteFile(url: URL(string: "https://example.com")!, name: name, owner: .people).safeName
        }
        #expect(name("a.pdf") == "a.pdf")
        #expect(name("../.x") == "-.x")
        #expect(name("..") == "file")
        #expect(name("") == "file")
        let long = name(String(repeating: "ã", count: 300) + ".pdf")
        #expect(long.hasSuffix(".pdf") && long.utf8.count <= 200)
    }
}

/// These use the Keychain of the person who runs them, so they run only on request.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["TRIAGEKIT_KEYCHAIN_TESTS"] == "1"))
struct KeychainTests {
    @Test func aSessionIsSavedChangedAndDeleted() throws {
        let store = KeychainTokenStore(service: "com.rrgmc.classapptriage.tests.\(UUID().uuidString)")
        defer { try? store.clear() }
        #expect(try store.load() == nil)
        var session = StoredSession(accessToken: "invented", refreshToken: nil, userID: 1, login: "ana@example.com")
        try store.save(session)
        #expect(try store.load() == session)
        session.accessToken = "changed"
        try store.save(session)
        #expect(try store.load() == session)
        try store.clear()
        #expect(try store.load() == nil)
        try store.clear()
    }
}
