import SwiftUI
import TriageKit

/// Names the parts that are missing, and leads to the place that shows them.
struct MissingPartsNotice: View {
    let parts: [MissingPart]
    let key: MessageKey
    /// Whether the message has a page on the web.
    let opensWeb: Bool

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(parts, id: \.self) { part in
                    Label(part.title, systemImage: part.systemImage).font(.headline)
                }
                Text(.Reader.unsupported).foregroundStyle(.secondary)
                if opensWeb { OpenInWebButton(key: key).buttonStyle(.bordered) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
