import SwiftUI
import TriageKit

// The place for the sharing of milestone M4. The types below are already connected to the rest of the
// app. Until then they show nothing.

/// The items that share the open message, in the Message menu.
struct SharingMenuItems: View {
    var body: some View { EmptyView() }
}

/// The same items for messages that were clicked with the right button.
struct SharingContextMenuItems: View {
    let window: MainWindowModel
    let keys: Set<MessageKey>
    var body: some View { EmptyView() }
}

struct SharingToolbarItems: CustomizableToolbarContent {
    let window: MainWindowModel
    var body: some CustomizableToolbarContent {
        if false { ToolbarItem(id: "sharing.none") { EmptyView() } }
    }
}
