import ClassApp
import Foundation
import InventedClassApp
import PDFKit
import Testing
import TriageKit
import UIKit

@testable import ClassAppTriageiOS

/// What leaves the app: the share sheet, copies and printed pages.
@MainActor @Suite(.serialized)
struct SharingTests {
    private let app = TestApp()
    private var sharing: SharingModel { app.model.screen.sharing }

    private func open(_ id: Int) async throws -> ListedMessage {
        await app.start()
        app.model.screen.open(key(id))
        await app.model.screen.reading?.reader.waitUntilDone()
        await app.model.services.library.reload()
        #expect(app.model.screen.shows(key(id)))
        return try #require(app.model.services.library.message(key(id)))
    }

    /// Without spaces and hyphens, because a page breaks its lines elsewhere.
    private func words(_ text: String) -> String {
        text.filter { !$0.isWhitespace && $0 != "-" && $0 != "\u{AD}" }
    }

    private func share(_ message: ListedMessage, as form: ShareForm) async throws -> Shareable {
        sharing.shared = nil
        sharing.share(message, as: form)
        await sharing.waitUntilDone()
        #expect(sharing.failure == nil && !sharing.isWorking)
        return try #require(sharing.shared)
    }

    // MARK: - Recipients

    @Test func nothingThatIsSharedNamesTheRecipientsOrTheLabel() async throws {
        let message = try await open(1002)
        let detail = try #require(app.model.screen.reading?.reader.detail)
        // The recipient, the name in the inbox, and the label.
        let label = try #require(message.message.label?.title)
        let secrets = ["3º ano", "Bia", label] + detail.tags.map(\.name)
        #expect(secrets.count > 3 && !label.isEmpty)

        var texts: [String] = []
        var names: [String] = []
        for form in ShareForm.allCases {
            let shared = try await share(message, as: form)
            names += [shared.title] + shared.files.map(\.lastPathComponent)
            if let text = shared.text { texts.append(text) }
            if form == .pdf {
                let pdf = try #require(PDFDocument(url: shared.files[0]))
                texts.append(pdf.string ?? "")
                texts += (pdf.documentAttributes ?? [:]).values.compactMap { $0 as? String }
            }
            // The subject that an email gets, and its text.
            for item in SharedItem.items(of: shared) {
                names.append(item.title)
                if let text = item.item as? String { texts.append(text) }
            }
        }
        let document = try await sharing.document(of: message)
        texts.append(printedText(of: document, on: CGRect(x: 0, y: 0, width: 595, height: 842)).text)
        #expect(texts.count { words($0).contains(words("Passeio ao parque")) } >= 4)
        for secret in secrets {
            #expect(!texts.contains { words($0).contains(words(secret)) }, "\(secret)")
            #expect(!names.contains { $0.contains(secret) }, "\(secret)")
        }
        app.remove()
    }

    @Test func aMomentIsSharedWithoutItsCaption() async throws {
        await app.start()
        let feed = try #require(app.model.screen.momentsFeed)
        feed.refresh()
        await feed.waitUntilDone()
        let moment = try #require(feed.moment(3001))
        sharing.share(moment.files(inboxID: feed.inboxID).map(\.file), of: moment)
        await sharing.waitUntilDone()
        let shared = try #require(sharing.shared)
        #expect(shared.text == nil && !shared.title.contains("pintura"))
        #expect(shared.files.map(\.lastPathComponent) == ["photo-garden.jpg", "photo-park.jpg", "photo-library.jpg"])
        app.remove()
    }

    // MARK: - What can be shared

    @Test func theFilesHaveReadableNames() async throws {
        let message = try await open(1002)
        #expect(try await share(message, as: .pdf).files.map(\.lastPathComponent) == ["Passeio ao parque.pdf"])
        #expect(
            try await share(message, as: .attachments).files.map(\.lastPathComponent)
                == ["Autorização do passeio.pdf", "Parque.jpg", "Recado da turma.wav"])
        let pictures = try await share(message, as: .picture)
        let picture = try #require(pictures.files.first)
        #expect(picture.lastPathComponent.hasPrefix("Passeio ao parque") && picture.pathExtension == "jpg")
        #expect(UIImage(contentsOfFile: picture.path)?.cgImage?.width == 1080)
        app.remove()
    }

    @Test func aMessageWithMissingImagesAsksFirst() async throws {
        let message = try await open(1002)
        app.server.behavior.isOffline = true
        sharing.share(message, as: .pdf)
        try await until { sharing.isAskingWithoutImages }
        sharing.goOnWithoutImages(false)
        await sharing.waitUntilDone()
        #expect(sharing.shared == nil && sharing.failure == nil)

        sharing.share(message, as: .pdf)
        try await until { sharing.isAskingWithoutImages }
        sharing.goOnWithoutImages(true)
        await sharing.waitUntilDone()
        #expect(sharing.shared?.files.count == 1)

        sharing.shared = nil
        sharing.share(message, as: .attachments)
        await sharing.waitUntilDone()
        #expect(sharing.shared == nil && sharing.failure != nil)
        app.remove()
    }

    @Test func anUnopenedMessageIsNotLoadedForSharing() async throws {
        await app.start()
        let message = try #require(app.model.services.library.message(key(1001)))
        #expect(!message.hasDetail && !app.model.screen.shows(message.key))
        sharing.share(message, as: .text)
        await sharing.waitUntilDone()
        #expect(sharing.shared == nil && sharing.failure != nil)
        #expect(!app.server.openedMessages.contains(1001))
        app.remove()
    }

    @Test func nothingIsSharedAfterALogout() async throws {
        let message = try await open(1002)
        sharing.share(message, as: .pdf)
        sharing.cancel()
        await sharing.waitUntilDone()
        #expect(sharing.shared == nil && sharing.failure == nil && !sharing.isWorking)
        app.remove()
    }

    @Test func aMessageIsCopiedAsText() async throws {
        let message = try await open(1007)
        let pasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        sharing.copyText(of: message, to: pasteboard)
        await sharing.waitUntilDone()
        #expect(pasteboard.string?.contains("A Viagem Inventada") == true)
        app.remove()
    }

    @Test func theShareSheetOpensAndCloses() async throws {
        let message = try await open(1007)
        let window = try TestWindow(app, .narrow)
        sharing.share(message, as: .text)
        try await until { window.sheet is UIActivityViewController }
        sharing.shared = nil
        try await until { window.sheet == nil }
        window.close()
        app.remove()
    }

    // MARK: - Printing

    /// Draws every page as the print system does, on a thread of its own.
    private func printedText(of document: MessageDocument, on paper: CGRect) -> (text: String, pages: Int) {
        let renderer = PaperRenderer(document, words: .app)
        renderer.paper = paper
        let data = DispatchQueue.global().sync {
            UIGraphicsPDFRenderer(bounds: paper).pdfData { context in
                for page in 0..<renderer.numberOfPages {
                    context.beginPage()
                    renderer.drawPage(at: page, in: paper)
                }
            }
        }
        let pdf = PDFDocument(data: data)
        return (pdf?.string ?? "", pdf?.pageCount ?? 0)
    }

    @Test(arguments: [CGSize(width: 595, height: 842), CGSize(width: 842, height: 595), CGSize(width: 298, height: 420)])
    func printingFollowsThePaper(paper: CGSize) async throws {
        let message = try await open(1006)
        let document = try await sharing.document(of: message)
        let printed = printedText(of: document, on: CGRect(origin: .zero, size: paper))
        #expect(printed.pages >= 2)
        let text = words(printed.text)
        for case .text(let part) in document.message.body.parts {
            for line in String(part.characters).split(separator: "\n") { #expect(text.contains(words(String(line)))) }
        }
        app.remove()
    }
}

/// Prints on a paper that the test chooses.
private nonisolated final class PaperRenderer: MessagePageRenderer, @unchecked Sendable {
    var paper = CGRect.zero
    override var paperRect: CGRect { paper }
    override var printableRect: CGRect { paper.insetBy(dx: 18, dy: 18) }
}
