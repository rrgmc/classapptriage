import AppKit
import ClassApp
import ImageIO
import InventedClassApp
import PDFKit
import Testing
import TriageKit

@testable import ClassAppTriageMac

@MainActor
struct SharingTests {
    /// Opens a message and returns it with its content.
    private func open(_ id: Int, in app: TestApp) async throws -> ListedMessage {
        await app.start()
        app.model.window.open(key(id))
        await app.model.window.reader.waitUntilDone()
        await app.model.services.library.reload()
        return try #require(app.model.window.sharedMessage)
    }

    /// Without spaces and hyphens, because a page breaks its lines elsewhere.
    private func words(_ text: String) -> String {
        text.filter { !$0.isWhitespace && $0 != "-" && $0 != "\u{AD}" }
    }

    private func document(html: String) -> MessageDocument {
        MessageDocument(
            message: SharedMessage(
                MessageDetail(id: 1, subject: "Título", rendered: html, entity: Entity(id: 1, fullname: "Escola")),
                body: MessageBody(parsing: html), unsupported: []))
    }

    private let small = PageFormat(size: CGSize(width: 300, height: 300), margin: 20, textSize: 12)

    // MARK: - Pages

    @Test func aLongMessageHasSeveralPagesWithAllOfItsText() async throws {
        let paragraphs = (1...150).map { "Parágrafo número \($0) com algumas palavras para encher a linha até o fim." }
        let document = document(html: paragraphs.map { "<p>\($0)</p>" }.joined() + "<ul><li>Fim</li></ul>")
        let pdf = try #require(PDFDocument(data: MessagePages(document, format: .pdf).pdf()))
        #expect(pdf.pageCount >= 4)
        let text = words(pdf.string ?? "")
        var position = text.startIndex
        for paragraph in ["Escola", "Título"] + paragraphs + ["Fim"] {
            let range = try #require(text.range(of: words(paragraph), range: position..<text.endIndex), "\(paragraph)")
            position = range.upperBound
        }
        for index in 0..<pdf.pageCount { #expect(pdf.page(at: index)?.string?.isEmpty == false) }
        #expect(pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String == "Título")
    }

    @Test func theInventedLongMessageIsComplete() async throws {
        let app = TestApp()
        let message = try await open(1006, in: app)
        let content = try await app.model.window.sharing.content(of: message).message
        let pdf = try #require(
            PDFDocument(data: MessagePages(MessageDocument(message: content), format: .pdf).pdf()))
        #expect(pdf.pageCount >= 2)
        let text = words(pdf.string ?? "")
        for case .text(let part) in content.body.parts {
            for line in String(part.characters).split(separator: "\n") { #expect(text.contains(words(String(line)))) }
        }
        app.remove()
    }

    @Test func aHeadingIsNeverAloneAtTheEndOfAPage() throws {
        let html = (1...40).map { "<h2>Assunto \($0)</h2><p>Primeira linha<br>Segunda linha do texto</p>" }.joined()
        for height in stride(from: CGFloat(300), through: 360, by: 10) {
            let format = PageFormat(size: CGSize(width: 300, height: height), margin: 20, textSize: 12)
            let pdf = try #require(PDFDocument(data: MessagePages(document(html: html), format: format).pdf()))
            #expect(pdf.pageCount > 5)
            for index in 0..<pdf.pageCount {
                let lines = (pdf.page(at: index)?.string ?? "").split(separator: "\n").filter { !words(String($0)).isEmpty }
                #expect(lines.last?.contains("Assunto") == false, "page \(index + 1), height \(height)")
            }
        }
    }

    @Test func aPictureMovesToTheNextPageInsteadOfBeingCut() throws {
        let context = try #require(
            CGContext(
                data: nil, width: 260, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try #require(context.makeImage())
        var document = document(html: "<p>Texto</p>")
        document.images = [image, image]
        #expect(MessagePages(document, format: small).count == 3)
    }

    @Test func aPictureIsAsTallAsItsContentAndLight() throws {
        let pictures = MessagePages(document(html: "<p>Texto</p>"), format: .picture).pictures()
        #expect(pictures.count == 1)
        let image = try #require(NSBitmapImageRep(data: pictures[0]))
        #expect(image.pixelsWide == 1080)
        #expect(image.pixelsHigh < 600)
        let corner = try #require(image.colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB))
        #expect(corner.redComponent > 0.98 && corner.greenComponent > 0.98 && corner.blueComponent > 0.98)
    }

    @Test func aLineThatIsTallerThanAPageIsNotLost() {
        let tiny = PageFormat(size: CGSize(width: 200, height: 40), margin: 18, textSize: 12)
        #expect(MessagePages(document(html: "<p>Um dois</p>"), format: tiny).count >= 3)
    }

    // MARK: - Printing

    @Test(arguments: [NSSize(width: 595, height: 842), NSSize(width: 842, height: 595), NSSize(width: 298, height: 420)])
    func printingFollowsThePaper(paper: NSSize) throws {
        let file = URL.temporaryDirectory.appending(path: "print-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: file) }
        let info = NSPrintInfo()
        info.paperSize = paper
        info.orientation = paper.width > paper.height ? .landscape : .portrait
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = file
        let lines = (1...80).map { "Linha \($0) da mensagem que é impressa." }
        let operation = MessagePrintView.operation(
            for: document(html: lines.map { "<p>\($0)</p>" }.joined()), info: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        #expect(operation.run())

        let pdf = try #require(PDFDocument(url: file))
        let bounds = try #require(pdf.page(at: 0)?.bounds(for: .mediaBox))
        #expect(abs(bounds.width - paper.width) < 2 && abs(bounds.height - paper.height) < 2)
        #expect(pdf.pageCount >= 2)
        let text = words(pdf.string ?? "")
        for line in lines { #expect(text.contains(words(line)), "\(line)") }
    }

    // MARK: - Recipients

    @Test func nothingThatIsSharedNamesTheRecipients() async throws {
        let app = TestApp()
        let message = try await open(1002, in: app)
        let secrets = ["3º ano", "Bia", "26"]
        #expect(app.model.window.reader.detail?.tags.isEmpty == false)

        let sharing = app.model.window.sharing
        let text = try #require(try await sharing.prepareText(of: message).text)
        let document = try await sharing.document(of: message)
        let pdf = try await sharing.preparePDF(of: document)
        let pictures = try await sharing.preparePictures(of: document)
        let attachments = try await sharing.prepareAttachments(of: message)
        let printed = try #require(PDFDocument(url: pdf.files[0])?.string)
        #expect(text.contains("Passeio ao parque") && printed.contains("Passeio ao parque"))
        #expect(document.lacksImages == false)

        // The day and the year of the date can hold these digits. A PDF loses the special space that some
        // languages put into the time, so compare without spaces.
        let date = words(try #require(document.message.date).formatted(date: .abbreviated, time: .shortened))
        let names = [pdf, pictures, attachments].flatMap { [$0.title] + $0.files.map(\.lastPathComponent) }
        for secret in secrets {
            #expect(!words(text).replacing(date, with: "").contains(words(secret)))
            #expect(!words(printed).replacing(date, with: "").contains(words(secret)))
            #expect(!names.contains { $0.contains(secret) })
        }
        app.remove()
    }

    @Test func theFilesHaveReadableNames() async throws {
        let app = TestApp()
        let message = try await open(1002, in: app)
        let sharing = app.model.window.sharing
        let document = try await sharing.document(of: message)
        #expect(try await sharing.preparePDF(of: document).files.map(\.lastPathComponent) == ["Passeio ao parque.pdf"])
        let pictures = try await sharing.preparePictures(of: document).files.map(\.lastPathComponent)
        #expect(pictures.first == (pictures.count > 1 ? "Passeio ao parque 1.jpg" : "Passeio ao parque.jpg"))
        #expect(
            try await sharing.prepareAttachments(of: message).files.map(\.lastPathComponent)
                == ["Autorização do passeio.pdf", "Parque.jpg", "Recado da turma.wav"])
        app.remove()
    }

    // MARK: - What can be shared

    @Test func missingPartsAreNamed() async throws {
        let app = TestApp()
        let message = try await open(1003, in: app)
        let text = try #require(try await app.model.window.sharing.prepareText(of: message).text)
        #expect(text.contains(String(localized: .Printing.notIncluded(parts: String(localized: .Messages.iconPoll)))))
        app.remove()
    }

    @Test func anUnopenedMessageIsNotLoadedForSharing() async throws {
        let app = TestApp()
        await app.start()
        let message = try #require(app.model.services.library.message(key(1001)))
        #expect(!message.hasDetail)
        await #expect(throws: SharingProblem.self) { try await app.model.window.sharing.prepareText(of: message) }
        #expect(!app.server.openedMessages.contains(1001))
        #expect(app.model.window.sharedMessage == nil)
        app.remove()
    }

    @Test func withoutAConnectionThePicturesAreMissed() async throws {
        let app = TestApp()
        let message = try await open(1002, in: app)
        app.server.behavior.isOffline = true
        let sharing = app.model.window.sharing
        #expect(try await sharing.document(of: message).lacksImages)
        await #expect(throws: SharingProblem.self) { try await sharing.prepareAttachments(of: message) }
        app.remove()
    }

    @Test func aMessageIsCopiedAsText() async throws {
        let app = TestApp()
        let message = try await open(1007, in: app)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        try await app.model.window.sharing.copyText(of: message, to: pasteboard)
        #expect(pasteboard.string(forType: .string)?.contains("A Viagem Inventada") == true)
        app.remove()
    }
}
