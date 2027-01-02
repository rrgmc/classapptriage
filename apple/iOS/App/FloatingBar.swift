import SwiftUI

/// The bars above the tab bar. They stay over what scrolls below them, as the tab bar does.
struct BottomBars: View {
    let screen: MainScreenModel
    /// What the tab has open, in a tab with messages.
    var reading: ReadingModel?
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let reading, reading.isSelecting {
                    SelectionBar(screen: screen, reading: reading)
                } else {
                    UndoBar(actions: screen.actions)
                }
            }
            .transition(reducesMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            if let exitDemo = app.exitDemo { DemoBar(exit: exitDemo) }
        }
        .animation(.default, value: reading?.isSelecting)
        .animation(.default, value: screen.actions.heldDeletion)
        .animation(.default, value: screen.actions.cameTooLate)
    }
}

/// A text with its buttons, in a bar that floats above the tab bar.
struct FloatingBar<Note: View, Buttons: View>: View {
    @ViewBuilder let note: Note
    @ViewBuilder let buttons: Buttons

    var body: some View {
        // With large letters, or on a narrow screen, the buttons go below the text.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                note.lineLimit(1)
                buttons
            }
            VStack(spacing: 0) {
                note.multilineTextAlignment(.center).padding(.top, 12)
                HStack(spacing: 12) { buttons }
            }
        }
        .buttonStyle(FloatingBarButtonStyle())
        .modifier(FloatingBarStyle())
    }
}

/// A plain button whose area for the finger is as high as the bar.
struct FloatingBarButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.tint))
            .opacity(isEnabled ? configuration.isPressed ? 0.5 : 1 : 0.35)
            .padding(.horizontal, 8)
            .padding(.vertical, 12)
            .contentShape(.rect)
    }
}

struct FloatingBarStyle: ViewModifier {
    var font = Font.footnote

    func body(content: Content) -> some View {
        content
            .font(font)
            // The bar stays over the list, so like the tab bar it does not grow without end.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            // Above the messages that scroll below it, as the tab bar is. The tint keeps their words from showing
            // through its own.
            .glassEffect(.regular.tint(Color(.systemBackground).opacity(0.7)), in: .rect(cornerRadius: 24))
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
    }
}
