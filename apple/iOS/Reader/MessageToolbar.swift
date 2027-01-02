import SwiftUI
import TriageKit

/// What can be done with the open message. Each feature has its items in its own folder, and one line here:
/// buttons for what people do often, and the menu for the rest.
struct MessageToolbar: ToolbarContent {
    let screen: MainScreenModel
    let message: ListedMessage

    var body: some ToolbarContent {
        ActionsToolbarItems(actions: screen.actions, message: message)
        ToolbarItem(placement: .topBarTrailing) { ShareMessageButton(screen: screen, message: message) }
        ToolbarItem(placement: .topBarTrailing) {
            Menu(.Reader.more, systemImage: "ellipsis") {
                NewRuleButton(screen: screen, message: message)
                PrintButton(screen: screen, message: message)
                // An invented message has no page on the web.
                if !screen.isDemo { OpenInWebButton(key: message.key) }
            }
        }
    }
}

struct OpenInWebButton: View {
    let key: MessageKey
    @Environment(\.openURL) private var openURL

    var body: some View { Button(.Reader.openInWeb, systemImage: "safari") { openURL(key.webURL) } }
}
