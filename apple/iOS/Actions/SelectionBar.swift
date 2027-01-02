import SwiftUI
import TriageKit

/// The commands for the selected messages, above the tab bar. A command ends the selection.
struct SelectionBar: View {
    let screen: MainScreenModel
    let reading: ReadingModel

    var body: some View {
        let messages = screen.selectedMessages
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                switchButton(messages)
                Spacer(minLength: 0)
                deleteButton(messages)
                Spacer(minLength: 0)
            }
            VStack(spacing: 0) {
                switchButton(messages)
                deleteButton(messages)
            }
        }
        .lineLimit(1)
        .buttonStyle(FloatingBarButtonStyle())
        .modifier(FloatingBarStyle(font: .subheadline.weight(.medium)))
        .accessibilityElement(children: .contain)
    }

    private func switchButton(_ messages: [ListedMessage]) -> some View {
        // When all of them are read, it marks them as unread.
        let marksUnread = !messages.isEmpty && !messages.contains(where: \.canBeMarkedRead)
        return Button(
            marksUnread ? .Actions.markUnread : .Actions.markRead,
            systemImage: marksUnread ? "envelope.badge" : "envelope.open"
        ) {
            if marksUnread { screen.actions.markUnread(messages) } else { screen.actions.markRead(messages) }
            reading.selected = nil
        }
        .disabled(!messages.contains { marksUnread ? $0.canBeMarkedUnread : $0.canBeMarkedRead })
    }

    private func deleteButton(_ messages: [ListedMessage]) -> some View {
        Button(.Actions.delete, systemImage: "trash", role: .destructive) {
            screen.actions.delete(messages)
            reading.selected = nil
        }
        .disabled(messages.isEmpty)
    }
}

/// Goes around a list of messages: selecting several, with a button that starts and ends it.
struct SelectionModifier: ViewModifier {
    let screen: MainScreenModel
    let reading: ReadingModel
    let messages: [ListedMessage]

    func body(content: Content) -> some View {
        content
            .environment(\.editMode, editMode)
            // The title needs its place.
            .toolbar(removing: reading.isSelecting ? .sidebarToggle : nil)
            .toolbar {
                if let selected = reading.selected {
                    let all = Set(messages.map(\.key))
                    let hasAll = selected.isSuperset(of: all)
                    ToolbarItem(placement: .topBarLeading) {
                        // A longer word would cut the title off.
                        Button(hasAll ? .Actions.none : .Actions.all) { reading.selected = hasAll ? [] : all }
                            .accessibilityLabel(Text(hasAll ? .Actions.deselectAll : .Actions.selectAll))
                            .disabled(messages.isEmpty)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(.Actions.done) { reading.selected = nil }.fontWeight(.semibold)
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(.Actions.select) { reading.selected = [] }.disabled(messages.isEmpty)
                    }
                }
            }
    }

    /// The system also starts it, when two fingers drag over the list.
    private var editMode: Binding<EditMode> {
        Binding { reading.isSelecting ? .active : .inactive } set: { mode in
            if mode.isEditing != reading.isSelecting { reading.selected = mode.isEditing ? [] : nil }
        }
    }
}
