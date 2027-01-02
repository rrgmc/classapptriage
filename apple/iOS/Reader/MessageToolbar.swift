import SwiftUI
import TriageKit

/// What can be done with the open message. Each feature has its items in its own folder, and one line here:
/// buttons for what people do often, and the menu for the rest.
struct MessageToolbar: ToolbarContent {
    let screen: MainScreenModel
    let message: ListedMessage

    var body: some ToolbarContent {
        ActionsToolbarItems(actions: screen.actions, message: message)
        // An invented message has no page on the web, and the menu has nothing else yet.
        if !screen.isDemo {
            ToolbarItem(placement: .topBarTrailing) {
                Menu(.Reader.more, systemImage: "ellipsis") { OpenInWebButton(key: message.key) }
            }
        }
    }
}

struct OpenInWebButton: View {
    let key: MessageKey
    @Environment(\.openURL) private var openURL

    var body: some View { Button(.Reader.openInWeb, systemImage: "safari") { openURL(key.webURL) } }
}
