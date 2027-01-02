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
    @State private var barsHeight: CGFloat = 0

    var body: some View {
        @Bindable var preview = reading.preview
        NavigationSplitView(preferredCompactColumn: $reading.column) {
            // Without a stack of its own, a list in a narrow window opens the empty message area as soon as one of
            // several messages is selected.
            NavigationStack {
                list
                    .toolbar { if !reading.isSelecting { SettingsToolbarItem(screen: screen) } }
                    .safeAreaPadding(.bottom, barsHeight)
            }
            .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 420)
        } detail: {
            MessageScreen(screen: screen, reading: reading)
                .toolbarTitleDisplayMode(.inline)
                .safeAreaPadding(.bottom, barsHeight)
        }
        .navigationSplitViewStyle(.balanced)
        .overlay(alignment: .bottom) {
            // The bars are for both columns. An inset of the split view would not reach what scrolls in them.
            BottomBars(screen: screen, reading: reading)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { barsHeight = $0 }
        }
        .quickLookPreview($preview.shown, in: preview.urls)
    }
}
