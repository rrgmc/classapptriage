import SwiftUI

/// Says above the tab bar that the messages are invented, and ends the demo.
struct DemoBar: View {
    let exit: () -> Void

    var body: some View {
        // With large letters, or on a narrow screen, the button goes below the text.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                note.lineLimit(1)
                button
            }
            VStack(spacing: 4) {
                note.multilineTextAlignment(.center)
                button
            }
        }
        .font(.footnote)
        // The bar stays over the list, so like the tab bar it does not grow without end.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        // Above the messages that scroll below it, as the tab bar is. The tint keeps their words from showing
        // through its own.
        .glassEffect(.regular.tint(Color(.systemBackground).opacity(0.7)), in: .rect(cornerRadius: 24))
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private var note: some View { Text(.Demo.note) }

    private var button: some View { Button(.Demo.exit, action: exit).fontWeight(.semibold) }
}
