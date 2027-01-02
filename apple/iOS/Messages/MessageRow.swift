import ClassApp
import ClassAppTriage
import SwiftUI
import TriageKit

/// A message in the list: who sent it, with a picture, its summary, its label and age, what it contains, and
/// the rule that chose its mailbox.
///
/// An unread message has a dot and bold text. A read one is gray as a whole, so that the difference is easy
/// to see in a long list. A selected one, such as the one that is open next to the list, is not, because its row
/// is gray. With the largest letters, the picture leaves its place to the words.
struct MessageRow: View {
    let message: ListedMessage
    var isSelected = false

    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var hasLargestLetters
    @ScaledMetric(relativeTo: .headline) private var dotSize = 10
    @ScaledMetric(relativeTo: .headline) private var pictureSize = 40

    private var isUnread: Bool { message.isRead == false }
    private var isGray: Bool { !isUnread && !isSelected }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            dot
            if !hasLargestLetters {
                PersonPicture(name: message.otherParty, picture: message.picture, size: pictureSize)
                    .opacity(isGray ? 0.65 : 1)
                    .padding(.trailing, 4)
            }
            VStack(alignment: .leading, spacing: 4) {
                header
                Text(verbatim: message.summary)
                    .font(.subheadline)
                    .fontWeight(isUnread ? .medium : .regular)
                    .foregroundStyle(isGray ? .secondary : .primary)
                    .lineLimit(hasLargestLetters ? 4 : 2)
                footer
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: message.spokenText))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// In the middle of the first line.
    private var dot: some View {
        Text(verbatim: " ")
            .font(.headline)
            .frame(width: dotSize)
            .overlay {
                Circle()
                    .fill(.tint)
                    .frame(width: dotSize, height: dotSize)
                    .opacity(isUnread ? 1 : 0)
            }
    }

    private var header: some View {
        let layout = hasLargestLetters
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if message.isSent {
                    Image(systemName: "arrowshape.turn.up.right")
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: message.otherParty)
                    .font(.headline)
                    .fontWeight(isUnread ? .semibold : .regular)
                    .foregroundStyle(isGray ? .secondary : .primary)
                    .lineLimit(hasLargestLetters ? 3 : 1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !hasLargestLetters { Spacer(minLength: 4) }
            if let date = message.date { AgeText(date: date) }
        }
    }

    @ViewBuilder private var footer: some View {
        let icons = MessageIcon.icons(for: message.message)
        let label = message.message.label.flatMap { $0.title.isEmpty ? nil : $0 }
        if label != nil || message.triage.rule != nil || !icons.isEmpty {
            let layout = hasLargestLetters
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 6))
            layout {
                if let label { LabelTag(label: label) }
                if let rule = message.triage.rule {
                    Text(plain: .Messages.rule(name: rule))
                        .lineLimit(hasLargestLetters ? 2 : 1)
                        .foregroundStyle(.secondary)
                }
                if !hasLargestLetters { Spacer(minLength: 0) }
                HStack(spacing: 6) {
                    ForEach(icons, id: \.self) { icon in
                        Image(systemName: icon.systemImage).foregroundStyle(.secondary)
                    }
                }
            }
            .font(.caption)
        }
    }
}
