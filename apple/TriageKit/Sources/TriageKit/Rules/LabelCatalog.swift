import ClassApp
import Foundation
import Observation

/// The labels of the person's schools, to choose from in a rule. They are kept for use without a
/// connection.
@MainActor @Observable
public final class LabelCatalog {
    /// The titles of all inboxes in alphabetical order, each once.
    public private(set) var titles: [String] = []

    @ObservationIgnored private let store: MailStore
    @ObservationIgnored private let library: MailLibrary
    @ObservationIgnored private let account: AccountSession

    public init(services: TriageServices) {
        store = services.store
        library = services.library
        account = services.account
    }

    /// Shows what is stored, and then what the server has now. Without an answer, the stored labels stay:
    /// a rule also accepts any other text.
    public func load() async {
        await showStored()
        guard let client = account.client else { return }
        for inbox in library.inboxes {
            do {
                try await store.save(try await client.labels(entityID: inbox.id), inboxID: inbox.id)
            } catch {
                let problem = SyncProblem(error)
                if problem == .sessionExpired { account.expire() }
                if problem.stopsSync { break }
            }
        }
        await showStored()
    }

    private func showStored() async {
        let stored = (try? await store.labels()) ?? []
        let used = library.inboxes.flatMap { $0.important + $0.routine }.compactMap(\.message.label)
        var seen: Set<String> = [""]
        titles = (stored + used).map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { seen.insert(foldedText($0)).inserted }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

extension SchemaPart {
    static let labels = SchemaPart(
        name: "labels",
        migrations: [
            """
            CREATE TABLE inbox_labels (
              inbox_id INTEGER PRIMARY KEY REFERENCES inbox (id) ON DELETE CASCADE,
              json BLOB NOT NULL
            );
            """
        ])
}

extension MailStore {
    /// The stored labels of every inbox.
    func labels() throws -> [MessageLabel] {
        try database().query("SELECT json FROM inbox_labels ORDER BY inbox_id") {
            Self.decode([MessageLabel].self, $0.data(0)) ?? []
        }.flatMap(\.self)
    }

    /// Replaces the labels of an inbox. Nothing happens when the inbox is no longer stored.
    func save(_ labels: [MessageLabel], inboxID: Int) throws {
        try database().execute(
            """
            INSERT INTO inbox_labels (inbox_id, json) SELECT id, ?2 FROM inbox WHERE id = ?1
            ON CONFLICT (inbox_id) DO UPDATE SET json = excluded.json
            """, [.integer(inboxID), .blob(try Self.encode(labels))])
    }
}
