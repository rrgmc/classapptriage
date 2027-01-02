import SwiftUI
import TriageKit

/// Says what is missing, and leads to the place that shows it.
struct MissingPartNotice: View {
    let part: MissingPart
    let key: MessageKey
    /// Whether the message has a page on the web.
    let opensWeb: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        GroupBox {
            HStack(spacing: 12) {
                Image(systemName: part.systemImage)
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(part.title).fontWeight(.medium)
                    Text(.Reader.unsupported)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button(.Reader.open) { openURL(key.webURL) }
                    .help(Text(.Reader.openInWeb))
                    .accessibilityLabel(Text(.Reader.openInWeb))
                    .disabled(!opensWeb)
            }
            .padding(8)
        }
    }
}
