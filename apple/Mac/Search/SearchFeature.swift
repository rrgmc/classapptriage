import SwiftUI
import TriageKit

/// Where a search looks.
enum SearchScope: Hashable, CaseIterable {
    /// Every message of the inbox. Apple's guidelines want the broader scope first.
    case inbox
    case mailbox
}

/// The search of the main window.
@Observable
final class SearchModel {
    var query = ""
    var scope = SearchScope.inbox
    /// Whether the search field is in use.
    var isPresented = false
    /// Whether the cursor is in the search field.
    fileprivate(set) var hasFocus = false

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

extension MainWindowModel {
    /// Whether keys go to a text. The Delete key must then not delete messages.
    var isEditingText: Bool { search.hasFocus || ruleDraft != nil || isSigningIn }

    /// Takes messages that the list no longer shows out of the selection, so that commands never act on
    /// something that cannot be seen.
    func deselectHiddenMessages() {
        let visible = selection.intersection(messages.map(\.key))
        if visible != selection { selection = visible }
    }
}

/// Goes around the list of messages, for the search field.
struct SearchModifier: ViewModifier {
    let window: MainWindowModel
    @Bindable private var search: SearchModel
    @FocusState private var hasFocus: Bool

    init(window: MainWindowModel) {
        self.window = window
        search = window.search
    }

    private struct Request: Equatable {
        var words: SearchWords
        var inbox: InboxContents?
    }

    func body(content: Content) -> some View {
        content
            .searchable(
                text: $search.query, isPresented: $search.isPresented, placement: .toolbar, prompt: Text(.Search.prompt)
            )
            .searchFocused($hasFocus)
            .onChange(of: hasFocus) { search.hasFocus = hasFocus }
            .searchScopes($search.scope, activation: .onSearchPresentation) {
                Text(.Search.scopeInbox).tag(SearchScope.inbox)
                Text(window.mailbox?.kind.title ?? .Search.scopeInbox).tag(SearchScope.mailbox)
            }
            .task(id: Request(words: SearchWords(search.query), inbox: search.isActive ? window.inbox : nil)) {
                await search.run(in: window.inbox)
                if !Task.isCancelled { window.deselectHiddenMessages() }
            }
            .onChange(of: search.scope) { window.deselectHiddenMessages() }
            .onDisappear {
                // Such as after a logout. No text of a message stays in the memory.
                search.end()
                search.hasFocus = false
                Task { await search.run(in: nil) }
            }
    }
}

/// Says that the search found nothing.
struct NoSearchResults: View {
    let search: SearchModel

    var body: some View {
        if search.isFinished {
            ContentUnavailableView {
                Label {
                    Text(plain: .Search.nothingFound(query: search.query.trimmingCharacters(in: .whitespaces)))
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            } description: {
                Text(.Search.nothingFoundHelp)
            } actions: {
                if search.scope == .mailbox {
                    Button(.Search.searchInbox) { search.scope = .inbox }
                }
            }
        }
    }
}

/// The item for the search, in the Edit menu.
struct SearchMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        Button(.Search.find) { window?.search.isPresented = true }
            .keyboardShortcut("f")
            .disabled(window?.mailbox == nil || window?.mailbox?.kind == .moments)
    }
}
