import ClassApp
import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

struct SharedMessageTests {
    private let words = SharedMessage.Words(
        date: { _ in "DATE" }, attachments: { "Attachments: \($0)" }, notIncluded: { "Not included: \($0)" },
        part: { "\($0)" }, images: "Images", unknownPart: "Unknown")

    private func shared(_ detail: MessageDetail, _ unsupported: [UnsupportedContent] = []) -> SharedMessage {
        SharedMessage(detail, body: MessageBody(parsing: detail.body), unsupported: unsupported)
    }

    @Test func theTextHasEverythingButTheRecipients() {
        let detail = MessageDetail(
            id: 1, subject: "Passeio", rendered: "<p>Olá!</p><ul><li>Boné</li><li>Água<ul><li>gelada</li></ul></li></ul>",
            summary: "resumo", recipientsCount: 26, sentAt: .now, entity: Entity(id: 1, fullname: "Escola"),
            user: User(id: 2, fullname: "Pessoa Secreta"), toEntity: ToEntity(id: 3, fullname: "Criança Secreta"),
            label: MessageLabel(id: 4, title: "Turma Secreta"), tags: [Tag(id: 5, name: "Grupo Secreto")],
            medias: [Media(id: 6, type: "IMAGE", uri: "https://example.com/a", filename: "Mapa.jpg")],
            reports: [
                Report(id: 7, name: "Diário", results: [ReportResult(name: "Sono", value: ["Bom", "Longo"])]),
                Report(id: 8, name: "Vazio"),
            ])
        let text = shared(detail, [.poll]).plainText(words)
        #expect(
            text == """
                Passeio
                Escola · DATE

                Olá!

                • Boné
                • Água
                    • gelada

                Diário
                Sono: Bom, Longo

                Attachments: Mapa.jpg
                Not included: poll
                """)
        for secret in ["Secret", "26"] { #expect(!text.contains(secret)) }
    }

    @Test func theSummaryStandsInForAMissingSubject() {
        #expect(shared(MessageDetail(id: 1, subject: "  ", summary: "Resumo")).title == "Resumo")
    }

    @Test func picturesThatTheTextCannotShowAreNamed() {
        let detail = MessageDetail(
            id: 1, rendered: "<p>A</p><img src=\"https://example.com/a.png\"><iframe></iframe>", summary: "S",
            medias: [
                Media(id: 1, type: "IMAGE", uri: "https://example.com/a", filename: "a.jpg"),
                Media(id: 2, type: "FILE", uri: "https://example.com/b", filename: "b.pdf"),
            ])
        let message = shared(detail)
        #expect(message.footer(words, showsImages: false) == ["Attachments: a.jpg, b.pdf", "Not included: Images, Unknown"])
        #expect(message.footer(words, showsImages: true) == ["Attachments: b.pdf", "Not included: Unknown"])
        #expect(
            message.footer(words, showsImages: true, lacksImages: true)
                == ["Attachments: b.pdf", "Not included: Images, Unknown"])
    }

    @Test(arguments: [
        ("<a href=\"https://example.com/x\">Leia <b>aqui</b></a>!", "Leia aqui (https://example.com/x)!"),
        ("<a href=\"https://www.example.com/\">example.com</a>", "example.com"),
        ("<a href=\"mailto:a@example.com\">escreva</a>", "escreva (a@example.com)"),
        ("<a href=\"tel:+15555550100\">+15555550100</a>", "+15555550100"),
        ("<p>Veja https://example.com/y</p>", "Veja https://example.com/y"),
    ])
    func linksShowTheirAddress(html: String, text: String) {
        let message = shared(MessageDetail(id: 1, rendered: "<p>\(html)</p>", summary: ""))
        #expect(message.plainText(words) == text)
    }

    // MARK: - File names

    @Test(arguments: [
        ("Mapa.jpg", "Mapa.jpg"), ("../../etc/passwd", "_.._etc_passwd.pdf"), ("a/b:c*?.png", "a_b_c_.png"),
        ("", "ClassApp.pdf"), ("...", "ClassApp.pdf"), (".hidden", "hidden.pdf"), ("a\nb\u{202E}gpj.exe", "a_b_gpj.exe"),
        ("Sem ponto", "Sem ponto.pdf"), ("Dr. Silva foi embora", "Dr. Silva foi embora.pdf"), (" x .txt ", "x.txt"),
    ])
    func fileNames(name: String, safe: String) {
        #expect(SafeFileName.file(name, fallback: "ClassApp", ending: "pdf") == safe)
    }

    @Test func aFileNameWithoutAnythingUsesTheFallback() {
        #expect(SafeFileName.file(nil, fallback: "ClassApp") == "ClassApp")
        #expect(SafeFileName.file("a.png", fallback: "x", ending: "jpeg", replacesEnding: true) == "a.jpeg")
    }

    @Test func fileNamesAreNeverTooLong() {
        for letter in ["a", "ç", "👨‍👩‍👧‍👦"] {
            let name = SafeFileName.file(String(repeating: letter, count: 500) + ".pdf", fallback: "x")
            #expect(name.hasSuffix(".pdf") && name.utf8.count < 255 && name.count <= 64)
        }
    }

    @Test func titlesBecomeWords() {
        #expect(SafeFileName.title("Reunião de pais: 14/08, às 19h!") == "Reunião de pais 14 08 às 19h")
        #expect(SafeFileName.title("?!") == "")
        #expect(SafeFileName.title(String(repeating: "palavra ", count: 30)).count <= 50)
    }

    @Test func equalNamesGetNumbers() {
        var taken: Set<String> = []
        #expect(SafeFileName.unique("a.jpg", taken: &taken) == "a.jpg")
        #expect(SafeFileName.unique("A.JPG", taken: &taken) == "A (2).JPG")
        #expect(SafeFileName.unique("a.jpg", taken: &taken) == "a (3).jpg")
        #expect(SafeFileName.unique("a", taken: &taken) == "a")
    }
}

@MainActor
struct SharedFilesTests {
    private let workspace = Workspace()
    private let server = InventedServer.quick()
    private let tokens = MemoryTokenStore(InventedServer.signedIn)

    private func start() async -> TriageServices {
        let services = workspace.services(server, tokenStore: tokens)
        await services.startAndSync()
        return services
    }

    private func isThere(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }

    private func file(_ path: String, _ name: String, on services: TriageServices) async throws -> RemoteFile {
        let detail = try await services.account.client?.message(id: 1002, entityID: firstInbox)
        let known = try #require(detail?.medias.first?.displayURI.flatMap(URL.init(string:)))
        return RemoteFile(
            url: known.deletingLastPathComponent().appending(path: path), name: name, owner: .message(key(1002)))
    }

    @Test func copiesHaveSafeNamesAndTheRightEnding() async throws {
        let services = await start()
        let files = [
            try await file("photo-park.jpg", "Parque.png", on: services),
            try await file("photo-garden.jpg", "Parque.jpeg", on: services),
            try await file("authorization.pdf", "../Autorização: 1.pdf", on: services),
            try await file("photo-library.jpg", "foto.JPG", on: services),
        ]
        let copies = try await services.sharedFiles.copy(files)
        #expect(
            copies.map(\.lastPathComponent)
                == ["Parque.jpeg", "Parque (2).jpeg", "_Autorização_ 1.pdf", "foto.JPG"])
        #expect(copies.allSatisfy(isThere))
    }

    @Test func nothingIsSharedWhenAFileIsMissing() async throws {
        let services = await start()
        let files = [
            try await file("photo-park.jpg", "a.jpg", on: services), try await file("missing", "b.jpg", on: services),
        ]
        await #expect(throws: FileCacheError.notLoaded) { try await services.sharedFiles.copy(files) }
    }

    @Test func sharedFilesGoAtTheNextStart() async throws {
        let services = await start()
        let url = try #require(try await services.sharedFiles.write([("a.pdf", Data("x".utf8))]).first)
        #expect(isThere(url))
        _ = await start()
        #expect(!isThere(url))
    }

    @Test func sharedFilesGoAtLogout() async throws {
        let services = await start()
        let url = try #require(try await services.sharedFiles.write([("a.pdf", Data("x".utf8))]).first)
        try await services.signOut()
        #expect(!isThere(url))
    }
}
