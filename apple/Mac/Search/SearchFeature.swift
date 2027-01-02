import SwiftUI
import TriageKit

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

/// The item for the search, in the Edit menu.
struct SearchMenuItems: View {
    @FocusedValue(\.mainWindow) private var window

    var body: some View {
        Button(.Search.find) { window?.search.isPresented = true }
            .keyboardShortcut("f")
            .disabled(window?.mailbox == nil || window?.mailbox?.kind == .moments)
    }
}
