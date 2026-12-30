import SwiftUI
import TriageKit

// The place for the rules of milestone M3. The types below are already connected to the rest of the app.
// Until then, the settings only show the rules.

/// The items that make a rule from the selected message, in the Message menu.
struct RulesMessageMenuItems: View {
    var body: some View { EmptyView() }
}

/// The same items for messages that were clicked with the right button.
struct RulesContextMenuItems: View {
    let window: MainWindowModel
    let keys: Set<MessageKey>
    var body: some View { EmptyView() }
}
