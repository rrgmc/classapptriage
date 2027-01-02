import SwiftUI

/// Says below the messages that they are invented, and ends the demo.
struct DemoBar: View {
    let exit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                Text(.Demo.note)
                    .foregroundStyle(.secondary)
                Button(.Demo.exit, action: exit)
                    .buttonStyle(.link)
            }
            .font(.callout)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .background(.bar)
    }
}
