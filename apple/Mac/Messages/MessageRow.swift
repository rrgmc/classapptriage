import ClassApp
import ClassAppTriage
import SwiftUI
import TriageKit

/// A message in the list: who sent it, with a picture, its summary, its label and age, what it contains, and
/// the rule that chose its mailbox.
///
/// An unread message has a dot and bold text. A read one is gray as a whole, so that the difference is easy
/// to see in a long list. The background stays plain, as a tinted one looks like a selection.
struct MessageRow: View {
    let message: ListedMessage

    private var isUnread: Bool { message.isRead == false }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle()
                .fill(.tint)
                .frame(width: 9, height: 9)
                .opacity(isUnread ? 1 : 0)
            PersonPicture(name: message.otherParty, picture: message.picture, size: 32)
                // Its top is a little above the letters of the first line.
                .alignmentGuide(.firstTextBaseline) { $0[.top] + 13 }
                .opacity(isUnread ? 1 : 0.65)
                .padding(.trailing, 2)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    if message.isSent {
                        Image(systemName: "arrowshape.turn.up.right")
                            .imageScale(.small)
                            .foregroundStyle(.secondary)
                    }
                    Text(message.otherParty)
                        .fontWeight(isUnread ? .bold : .regular)
                        .foregroundStyle(isUnread ? .primary : .secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let date = message.date { AgeText(date: date) }
                }
                Text(message.summary)
                    .fontWeight(isUnread ? .medium : .regular)
                    .foregroundStyle(isUnread ? .primary : .secondary)
                    .lineLimit(2)
                footer
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(message.spokenText))
    }

    @ViewBuilder private var footer: some View {
        let icons = MessageIcon.icons(for: message.message)
        let label = message.message.label.flatMap { $0.title.isEmpty ? nil : $0 }
        if label != nil || message.triage.rule != nil || !icons.isEmpty {
            HStack(spacing: 6) {
                if let label { LabelTag(label: label) }
                if let rule = message.triage.rule {
                    Text(plain: .Messages.rule(name: rule))
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                        .help(Text(.Messages.ruleHelp))
                }
                Spacer(minLength: 0)
                ForEach(icons, id: \.self) { icon in
                    Image(systemName: icon.systemImage)
                        .foregroundStyle(.secondary)
                        .help(Text(icon.title))
                }
            }
            .font(.caption)
        }
    }
}
