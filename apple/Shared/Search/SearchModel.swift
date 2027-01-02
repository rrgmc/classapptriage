import Foundation
import Observation
import TriageKit

/// Where a search looks.
enum SearchScope: Hashable, CaseIterable {
    /// Every message of the inbox. Apple's guidelines want the broader scope first.
    case inbox
    case mailbox
}

/// A search in the messages of an inbox.
@Observable
final class SearchModel {
    var query = ""
    var scope = SearchScope.inbox
    /// Whether the search field is in use.
    var isPresented = false
    /// Whether the cursor is in the search field.
    var hasFocus = false

    /// What the last finished search looked for, and what it found in the inbox.
    private var finished = SearchWords("")
    private var found: Set<MessageKey> = []
    @ObservationIgnored private let engine: MessageSearch

    init(store: MailStore) { engine = MessageSearch(store: store) }

    private var words: SearchWords { SearchWords(query) }

    /// Whether the list shows the messages that were found.
    var isActive: Bool { !words.isEmpty }
    /// False while the first messages are still being searched for the current words.
    var isFinished: Bool { finished == words }

    /// What the window's title says instead of the mailbox while the list shows more than it.
    var title: LocalizedStringResource? { isActive && scope == .inbox ? .Search.scopeInbox : nil }

    /// The messages that the list shows.
    func results(in inbox: InboxContents, kind: MailboxKind) -> [ListedMessage] {
        // Moments have a list of their own, without a search.
        guard isActive, kind != .moments else { return inbox.messages(in: kind) }
        if scope == .mailbox { return inbox.messages(in: kind).filter { found.contains($0.key) } }
        return (inbox.important + inbox.routine).filter { found.contains($0.key) }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// Searches an inbox. Another call may cancel it.
    func run(in inbox: InboxContents?) async {
        let words = words
        guard !words.isEmpty, let inbox else {
            finished = SearchWords("")
            found = []
            await engine.clear()
            return
        }
        guard let matches = try? await engine.matches(for: words, in: inbox.important + inbox.routine),
            !Task.isCancelled
        else { return }
        found = matches
        finished = words
    }

    /// Goes back to the whole mailbox.
    func end() {
        query = ""
        isPresented = false
    }
}
