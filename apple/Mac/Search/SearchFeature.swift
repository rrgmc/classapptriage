import SwiftUI
import TriageKit

// The place for the search of milestone M3. The types below are already connected to the rest of the app.
// Until then they show nothing.

/// The search of the main window.
@Observable
final class SearchModel {
    /// The messages that the list shows.
    func results(in messages: [ListedMessage]) -> [ListedMessage] { messages }
}

/// Goes around the list of messages, such as for the search field.
struct SearchModifier: ViewModifier {
    @Bindable var search: SearchModel
    func body(content: Content) -> some View { content }
}

/// The items for the search, in the Edit menu.
struct SearchMenuItems: View {
    var body: some View { EmptyView() }
}
