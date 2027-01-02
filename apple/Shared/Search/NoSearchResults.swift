import SwiftUI
import TriageKit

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
