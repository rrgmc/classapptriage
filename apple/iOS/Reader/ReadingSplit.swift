import QuickLook
import SwiftUI
import TriageKit

/// A list of messages and the open message: side by side in a wide window, and one after the other in a narrow one.
///
/// The system says which windows are wide. The message stays open when the window changes.
struct ReadingSplit<MessageList: View>: View {
    let screen: MainScreenModel
    @Bindable var reading: ReadingModel
    @ViewBuilder let list: MessageList
    @Environment(AppModel.self) private var app
    @State private var demoBarHeight: CGFloat = 0

    var body: some View {
        @Bindable var preview = reading.preview
        NavigationSplitView(preferredCompactColumn: $reading.column) {
            list
                .toolbar { SettingsToolbarItem(screen: screen) }
                .safeAreaPadding(.bottom, demoBarHeight)
                .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 420)
        } detail: {
            MessageScreen(screen: screen, reading: reading)
                .toolbarTitleDisplayMode(.inline)
                .safeAreaPadding(.bottom, demoBarHeight)
        }
        .navigationSplitViewStyle(.balanced)
        .overlay(alignment: .bottom) {
            // One bar for both columns. An inset of the split view would not reach what scrolls in them.
            if let exitDemo = app.exitDemo {
                DemoBar(exit: exitDemo).onGeometryChange(for: CGFloat.self, of: \.size.height) { demoBarHeight = $0 }
            }
        }
        .quickLookPreview($preview.shown, in: preview.urls)
    }
}
