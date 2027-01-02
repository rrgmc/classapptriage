import SwiftUI
import TriageKit

/// Says that the search found nothing.
struct NoSearchResults<Action: View>: View {
    let search: SearchModel
    /// What may find more.
    @ViewBuilder let action: Action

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
                action
            }
        }
    }
}
