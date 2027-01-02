import ClassApp
import Foundation
import InventedClassApp
import SwiftUI
import Testing
import TriageKit
import UIKit

@testable import ClassAppTriageiOS

/// Opening messages and their files.
@MainActor @Suite(.serialized)
struct ReaderTests {
    private let app = TestApp()
    private var screen: MainScreenModel { app.model.screen }
    private var services: TriageServices { app.model.services }
    private var all: [ListedMessage] { services.library.inboxes.flatMap { $0.important + $0.routine } }

    /// Opens a message and waits until it is there or unavailable.
    private func open(_ key: MessageKey) async throws -> MessageReader {
        screen.open(key)
        let reader = try #require(screen.reading).reader
        await reader.waitUntilDone()
        return reader
    }

    // MARK: - Every message

    @Test(arguments: [TestWindow.Width.narrow, .wide])
    func everyInventedMessageOpensWithTheLargestText(_ width: TestWindow.Width) async throws {
        await app.start()
        let messages = all
        #expect(messages.count == app.server.content { $0.messages.count })
        let window = try TestWindow(app, width, textSize: .accessibilityExtraExtraExtraLarge)
        for message in messages {
            let id = message.key.messageID
            let reader = try await open(message.key)
            #expect(reader.phase == .shown, "\(id)")
            let parts = reader.body.parts.count { if case .text = $0 { true } else { false } }
            // In a narrow window, the list leaves the screen while the message moves in.
            try await until {
                window.message != nil && window.texts.count == parts && (window.list != nil) == (width == .wide)
            }
            try await window.update()
            let view = try #require(window.message)
            #expect(view.contentSize.height > 100, "\(id)")
            // Nothing is wider than the screen, and no text is cut.
            #expect(view.contentSize.width <= view.bounds.width, "\(id)")
            for text in window.texts {
                let needed = text.sizeThatFits(CGSize(width: text.bounds.width, height: .greatestFiniteMagnitude))
                #expect(text.bounds.height >= needed.height.rounded(.down), "\(id)")
            }
        }
        window.close()
        app.remove()
    }

    // MARK: - The window

    @Test func aMessageStaysOpenWhenTheWindowChanges() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        let reader = try await open(key(1006))
        try await until { window.message != nil && window.list == nil }
        window.resize(.wide)
        try await until { window.message != nil && window.list != nil }
        window.resize(.narrow)
        try await until { window.message != nil && window.list == nil }
        try await window.update()
        #expect(reader.key == key(1006))
        #expect(app.server.openedMessages.count { $0 == 1006 } == 2, "Once by the sync, and once when it was opened")
        window.close()
        app.remove()
    }

    @Test func aDeletedMessageLeavesTheScreen() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        _ = try await open(key(1003))
        try await until { window.message != nil && window.list == nil }
        screen.actions.delete([try #require(screen.reading?.reader.listed)])
        try await until { window.message == nil && window.list != nil }
        #expect(screen.reading?.key == nil)
        window.close()
        app.remove()
    }

    @Test func anEmptyMessageAreaStaysBehindTheListInANarrowWindow() async throws {
        await app.start()
        let window = try TestWindow(app, .wide)
        try await until { window.list != nil }
        #expect(window.message == nil)
        window.resize(.narrow)
        try await window.update()
        try await until { window.list != nil }
        #expect(screen.reading?.column == .sidebar)
        window.close()
        app.remove()
    }

    @Test func goingBackClosesTheMessage() async throws {
        await app.start()
        let window = try TestWindow(app, .narrow)
        let reader = try await open(key(1002))
        try await until { window.message != nil && window.list == nil }
        try window.goBack()
        try await until { reader.key == nil && window.list != nil }
        #expect(reader.detail == nil)
        // The same message opens again.
        _ = try await open(key(1002))
        try await until { window.message != nil && window.list == nil }
        window.close()
        app.remove()
    }

    // MARK: - Which message is open

    @Test func eachTabKeepsItsMessage() async throws {
        await app.start()
        _ = try await open(key(1002))
        #expect(screen.tab == .important)
        _ = try await open(key(1005))
        #expect(screen.tab == .routine)
        screen.tab = .important
        #expect(screen.reading?.key == key(1002))
        #expect(screen.readings[.routine]?.key == key(1005))
        // Another inbox has other messages.
        screen.inboxID = InventedContent.inboxIDs[1]
        #expect(screen.readings.values.allSatisfy { $0.key == nil })
        app.remove()
    }

    @Test func aMessageThatIsGoneIsClosed() async throws {
        await app.start()
        let reader = try await open(key(1002))
        app.server.update { $0.delete(id: 1002, inboxID: InventedContent.inboxIDs[0]) }
        services.sync.sync()
        await app.sync()
        #expect(reader.key == nil)
        app.remove()
    }

    @Test func logoutClosesTheMessage() async throws {
        await app.start()
        let reader = try await open(key(1002))
        try await services.signOut()
        screen.followLibrary()
        #expect(reader.key == nil && reader.detail == nil)
        app.remove()
    }

    // MARK: - Read and unread

    @Test func anOpenedMessageIsReadThroughTheQueue() async throws {
        await app.start()
        // Nothing of an unread message was loaded ahead.
        let unread = Set(all.filter { $0.isRead == false }.map(\.key.messageID))
        #expect(!unread.isEmpty && unread.isDisjoint(with: app.server.openedMessages))

        _ = try await open(key(1001))
        await services.library.reload()
        #expect(services.library.message(key(1001))?.isRead == true)
        #expect(services.library.waitingChanges == 1)
        #expect(app.server.receivedChanges.isEmpty)
        services.sync.sync()
        await app.sync()
        #expect(app.server.receivedChanges.map(\.messageIDs) == [[1001]])
        #expect(app.server.receivedChanges.first?.status == "READ")
        app.remove()
    }

    // MARK: - Without a connection

    @Test func storedMessagesOpenWithoutAConnection() async throws {
        await app.start()
        app.server.behavior.isOffline = true
        let stored = all.filter(\.hasDetail)
        let missing = all.filter { !$0.hasDetail }
        #expect(!stored.isEmpty && !missing.isEmpty)
        for message in stored {
            let reader = try await open(message.key)
            #expect(reader.phase == .shown, "\(message.key.messageID)")
        }
        for message in missing {
            let reader = try await open(message.key)
            #expect(reader.phase == .unavailable(.noConnection), "\(message.key.messageID)")
        }
        await services.library.reload()
        // A message that could not be shown is still unread.
        #expect(missing.allSatisfy { services.library.message($0.key)?.isRead == $0.isRead })
        app.remove()
    }

    @Test func aMissingMessageIsLoadedWhenTheConnectionIsBack() async throws {
        await app.start()
        app.server.behavior.isOffline = true
        try await until { !services.sync.isOnline }
        let behind = try await open(key(1005))
        let inFront = try await open(key(1001))
        #expect(inFront.phase == .unavailable(.noConnection))
        app.server.behavior.isOffline = false
        try await until { inFront.phase == .shown }
        // Nobody saw the one in the other tab, so it waits, and stays unread.
        #expect(behind.phase == .unavailable(.noConnection))
        #expect(!app.server.openedMessages.contains(1005))
        screen.tab = .routine
        try await until { behind.phase == .shown }
        app.remove()
    }

    // MARK: - Files

    @Test func filesAreKeptAndOpenWithoutAConnection() async throws {
        await app.start()
        let reader = try await open(key(1002))
        let detail = try #require(reader.detail)
        let preview = try #require(screen.reading).preview
        let files = detail.medias.compactMap { Attachment($0, owner: .message(key(1002)))?.file }
        #expect(files.map(\.name) == ["Autorização do passeio.pdf", "Parque.jpg", "Recado da turma.wav"])
        preview.available = files

        preview.open(files[0])
        #expect(preview.loading == files[0])
        await preview.waitUntilDone()
        #expect(preview.shown?.lastPathComponent == files[0].name)
        preview.shown = nil

        app.server.behavior.isOffline = true
        preview.open(files[1])
        await preview.waitUntilDone()
        #expect(preview.shown == nil)
        #expect(preview.failed == files[1] && !preview.isStored(files[1]))

        preview.open(files[0])
        #expect(preview.shown != nil && preview.failed == nil)
        #expect(preview.urls.count == 1, "Only what is stored can be shown next")
        screen.reading?.key = nil
        #expect(preview.shown == nil && preview.available.isEmpty)
        app.remove()
    }

    @Test func everyKindOfFileHasItsPicture() async throws {
        await app.start()
        let reader = try await open(key(1002))
        let medias = try #require(reader.detail).medias
        let pictures = medias.compactMap { Attachment($0, owner: .message(key(1002)))?.systemImage }
        #expect(pictures == ["doc.text", "photo", "waveform"])
        #expect(pictures.allSatisfy { UIImage(systemName: $0) != nil })
        app.remove()
    }

    // MARK: - Parts

    @Test func onlyPartsThatTheAppDoesNotShowAreNamed() async throws {
        await app.start()
        let poll = try #require(services.library.message(key(1003))).message
        #expect(MissingPart.parts(of: poll, messageBody: MessageBody()).isEmpty)
        let others = try #require(services.library.message(key(1010))).message
        #expect(
            MissingPart.parts(of: others, messageBody: MessageBody(parsing: "<iframe></iframe>"))
                == [.known(.form), .known(.event), .known(.charge)])
        app.remove()
    }

    // MARK: - Text

    @Test func bodyTextHasFontsAndLinks() throws {
        let body = MessageBody(
            parsing: "<h3>Um</h3><p><b>dois</b> <i>três</i> <a href=\"https://example.com/a\">link</a></p>")
        guard case .text(let text)? = body.parts.first else { throw NoText() }
        let styled = BodyStyle.attributedString(for: text, size: 17)
        func font(_ word: String) throws -> UIFont {
            let start = (styled.string as NSString).range(of: word).location
            return try #require(styled.attribute(.font, at: start, effectiveRange: nil) as? UIFont)
        }
        #expect(try font("Um").pointSize > 17)
        #expect(try font("dois").fontDescriptor.symbolicTraits.contains(.traitBold))
        #expect(try font("três").fontDescriptor.symbolicTraits.contains(.traitItalic))
        let link = (styled.string as NSString).range(of: "link").location
        #expect(styled.attribute(.link, at: link, effectiveRange: nil) as? URL == URL(string: "https://example.com/a"))
    }

    @Test func onlyListItemsHang() throws {
        let body = MessageBody(parsing: "<ul><li>item</li></ul><blockquote><p>quotation</p></blockquote>")
        guard case .text(let text)? = body.parts.first else { throw NoText() }
        let styled = BodyStyle.attributedString(for: text, size: 17)
        func style(_ word: String) throws -> NSParagraphStyle {
            let paragraph = (styled.string as NSString).paragraphRange(for: (styled.string as NSString).range(of: word))
            return try #require(
                styled.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil) as? NSParagraphStyle)
        }
        #expect(try style("item").headIndent > style("item").firstLineHeadIndent)
        #expect(try style("quotation").headIndent == style("quotation").firstLineHeadIndent)
        #expect(try style("quotation").headIndent > 0)
    }

    @Test func bodyTextIsAsTallAsItsLines() throws {
        let words = AttributedString(String(repeating: "palavra ", count: 200))
        func height(width: CGFloat, _ size: DynamicTypeSize = .large) -> CGFloat {
            UIHostingController(rootView: BodyText(text: words).dynamicTypeSize(size))
                .sizeThatFits(in: CGSize(width: width, height: 100_000)).height
        }
        #expect(height(width: 300) > height(width: 600) * 1.6)
        #expect(height(width: 300, .accessibility5) > height(width: 300) * 4)
    }
}

private struct NoText: Error {}
