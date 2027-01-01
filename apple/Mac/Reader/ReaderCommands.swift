import SwiftUI
import TriageKit

/// The items for the open message and its attachments, in the Message menu.
struct ReaderMenuItems: View {
    @FocusedValue(\.mainWindow) private var window
    @Environment(\.openURL) private var openURL

    var body: some View {
        let file = window?.preview.target
        Button(.Reader.quickLookAttachment) { if let window, let file { window.preview.toggle(file) } }
            .keyboardShortcut("y")
            .disabled(file == nil)
        Button(.Reader.openAttachment) { if let window, let file { window.preview.open(file) } }
            .disabled(file == nil)
        Button(.Reader.saveAttachment) { if let window, let file { window.preview.save(file) } }
            .disabled(file == nil)
        Divider()
        Button(.Reader.openInWeb) { if let url = window?.reader.key?.webURL { openURL(url) } }
            .disabled(window?.reader.key == nil || window?.isDemo == true)
    }
}

/// The items for messages that were clicked with the right button.
struct ReaderContextMenuItems: View {
    let window: MainWindowModel
    let keys: Set<MessageKey>
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(.Reader.openInWeb) { if let key = keys.first { openURL(key.webURL) } }
            .disabled(keys.count != 1 || window.isDemo)
    }
}

struct ReaderToolbarItems: CustomizableToolbarContent {
    let window: MainWindowModel

    var body: some CustomizableToolbarContent {
        ToolbarItem(id: "quickLook") {
            Button {
                if let file = window.preview.target { window.preview.toggle(file) }
            } label: {
                Label(.Reader.quickLook, systemImage: "eye")
            }
            .help(Text(.Reader.quickLookAttachment))
            .disabled(window.preview.target == nil)
        }
        ToolbarItem(id: "openInWeb") {
            OpenInWebButton(window: window)
        }
        .defaultCustomization(.hidden)
    }
}

private struct OpenInWebButton: View {
    let window: MainWindowModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if let url = window.reader.key?.webURL { openURL(url) }
        } label: {
            Label(.Reader.openInWeb, systemImage: "safari")
        }
        .help(Text(.Reader.openInWeb))
        .disabled(window.reader.key == nil || window.isDemo)
    }
}
