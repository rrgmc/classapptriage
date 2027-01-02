import SwiftUI
import TriageKit

/// The title of a message, who sent it to whom and when, and its label. With the largest letters, the picture
/// leaves its place to the words.
struct MessageHeader: View {
    let content: MessageHeaderContent
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var hasLargestLetters
    @ScaledMetric(relativeTo: .headline) private var pictureSize = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: content.title)
                .font(.title2.weight(.semibold))
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 12) {
                if !hasLargestLetters {
                    PersonPicture(name: content.sender, picture: content.picture, size: pictureSize)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: content.sender).font(.headline)
                    Group {
                        if let recipients = content.recipientsText { Text(plain: recipients) }
                        if let date = content.date {
                            Text(date, format: .dateTime.day().month(.abbreviated).year().hour().minute())
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    if let label = content.label { LabelTag(label: label).font(.caption).padding(.top, 2) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
