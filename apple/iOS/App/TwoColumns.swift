import SwiftUI

/// A list and what it has open: side by side in a wide window, and one after the other in a narrow one.
struct TwoColumns<Content: View, Detail: View>: View {
    /// What a narrow window shows.
    @Binding var column: NavigationSplitViewColumn
    @ViewBuilder let content: Content
    @ViewBuilder let detail: Detail
    @Environment(\.horizontalSizeClass) private var width
    /// Left to the system, iOS 17 can hide the list at first.
    @State private var visibility = NavigationSplitViewVisibility.all

    /// In a narrow window, the split view of iOS 17 does not always go back to the list when the model closes what is
    /// open, such as a deleted message. A stack does.
    private var needsStack: Bool {
        if #available(iOS 26, *) { false } else { width == .compact }
    }

    private var isDetailOpen: Binding<Bool> {
        Binding { column == .detail } set: { if !$0 { column = .sidebar } }
    }

    var body: some View {
        if needsStack {
            NavigationStack {
                content.navigationDestination(isPresented: isDetailOpen) {
                    detail
                }
            }
        } else {
            NavigationSplitView(columnVisibility: $visibility, preferredCompactColumn: $column) {
                // Without a stack of its own, a list in a narrow window opens the empty area as soon as one of several
                // messages is selected.
                NavigationStack { content }.navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 420)
            } detail: {
                detail
            }
            .navigationSplitViewStyle(.balanced)
        }
    }
}
