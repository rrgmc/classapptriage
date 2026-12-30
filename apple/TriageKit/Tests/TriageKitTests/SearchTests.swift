import Foundation
import InventedClassApp
import Testing

@testable import TriageKit

@MainActor
@Suite struct SearchTests {
    private let workspace = Workspace()
    private let server = InventedServer.quick()

    private func app() async -> TriageServices {
        let app = workspace.services(server, tokenStore: MemoryTokenStore(InventedServer.signedIn))
        await app.startAndSync()
        return app
    }

    private func find(_ query: String, in app: TriageServices, inbox: Int = firstInbox) async throws -> Set<Int> {
        let contents = try #require(app.library.inbox(inbox))
        let found = try await MessageSearch(store: app.store)
            .matches(for: SearchWords(query), in: contents.important + contents.routine)
        return Set(found.map(\.messageID))
    }

    @Test func findsSenderSummaryAndLabelWithoutCaseAndAccents() async throws {
        let app = await app()
        #expect(try await find("REUNIAO", in: app) == [1001])
        #expect(try await find("reunião", in: app) == [1001])
        #expect(try await find("livro BIBLIOTECA invéntada", in: app) == [1006, 1007])
        #expect(try await find("comunicados", in: app) == [1001, 1006, 1010])
        // The words can be in different places: here in the summary and in the sender.
        #expect(try await find("secretaria enquete", in: app) == [1003, 1008, 1009])
        #expect(try await find("nothing like this", in: app) == [])
        #expect(try await find("  ", in: app) == [])
    }

    @Test func findsTheStoredFullTextWithoutAConnection() async throws {
        _ = await app()
        server.behavior.isOffline = true
        let app = await app()
        #expect(app.sync.problem == .noConnection)
        // In the text of the body, but neither in the tags nor in the address of a link.
        #expect(try await find("renovar", in: app) == [1007])
        #expect(try await find("alergias", in: app) == [1006])
        #expect(try await find("blockquote", in: app) == [])
        // The name of a file.
        #expect(try await find("apresentacao.mp4", in: app) == [1012])
        // Nobody has opened this message, so its text is not here.
        #expect(try await find("auditório", in: app) == [])
    }

    @Test func findsTheRowsOfReports() async throws {
        let app = await app()
        try await app.store.save(app.account.client!.message(id: 1004, entityID: firstInbox), for: key(1004))
        #expect(try await find("brocolis", in: app) == [1004])
    }

    @Test func aMessageThatWasOpenedMeanwhileIsFound() async throws {
        let app = await app()
        let search = MessageSearch(store: app.store)
        let messages = try #require(app.library.inbox(firstInbox)).important
        #expect(try await search.matches(for: SearchWords("auditorio"), in: messages) == [])
        try await app.store.save(app.account.client!.message(id: 1001, entityID: firstInbox), for: key(1001))
        #expect(try await search.matches(for: SearchWords("auditorio"), in: messages) == [key(1001)])
    }
}
