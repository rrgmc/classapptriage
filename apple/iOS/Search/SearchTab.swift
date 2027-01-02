import SwiftUI
import TriageKit

/// The search in the stored messages of an inbox, Important and Routine. It needs no connection.
struct SearchTab: View {
    let screen: MainScreenModel

    var body: some View {
        if let reading = screen.readings[.search] {
            ReadingSplit(screen: screen, reading: reading) { SearchList(screen: screen, reading: reading) }
        }
    }
}

/// The messages that were found, with the same commands as the other lists.
private struct SearchList: View {
    let screen: MainScreenModel
    let reading: ReadingModel
    @Bindable private var search: SearchModel

    init(screen: MainScreenModel, reading: ReadingModel) {
        self.screen = screen
        self.reading = reading
        search = screen.search
    }

    private struct Request: Equatable {
        var words: SearchWords
        var inbox: InboxContents?
    }

    var body: some View {
        let messages = screen.messages(in: .search)
        MessageRows(screen: screen, reading: reading, messages: messages) {
            if messages.isEmpty { emptyList.modifier(EmptyListRow()) }
        }
        .navigationTitle(Text(title(messages.count)))
        .modifier(InboxTitle(screen: screen))
        .searchable(
            text: $search.query, isPresented: $search.isPresented, placement: .navigationBarDrawer(displayMode: .always),
            prompt: Text(.Search.prompt))
        .task(id: Request(words: SearchWords(search.query), inbox: search.isActive ? screen.inbox : nil)) {
            await search.run(in: screen.inbox)
        }
        .onChange(of: search.isFinished ? messages.count : nil) { _, count in
            guard let count, search.isActive else { return }
            AccessibilityNotification.Announcement(String(localized: .Search.found(count: count))).post()
        }
    }

    private func title(_ count: Int) -> LocalizedStringResource {
        if let title = reading.title { return title }
        return search.isActive && count > 0 ? .Search.foundShort(count: count) : .Search.prompt
    }

    @ViewBuilder private var emptyList: some View {
        if search.isActive {
            NoSearchResults(search: search) {
                if screen.inbox?.hasMore == true { LoadOlderButton(services: screen.services, inbox: screen.inbox) }
            }
        } else {
            ContentUnavailableView {
                Label(.Search.start, systemImage: "magnifyingglass")
            } description: {
                Text(.Search.startHelp)
            }
        }
    }
}
