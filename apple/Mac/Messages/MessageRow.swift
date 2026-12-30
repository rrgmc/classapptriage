import ClassApp
import ClassAppTriage
import SwiftUI
import TriageKit

/// A message in the list: who sent it, with a picture, its summary, its label and age, what it contains, and
/// the rule that chose its mailbox.
///
/// An unread message has a dot, bold text and a tinted background. A read one is gray as a whole, so that the
/// difference is easy to see in a long list, also without colors.
struct MessageRow: View {
    let message: ListedMessage

    private var isUnread: Bool { message.isRead == false }
    private var summary: String {
        message.message.summary.isEmpty ? String(localized: .Messages.noSummary) : message.message.summary
    }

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
                Text(summary)
                    .fontWeight(isUnread ? .medium : .regular)
                    .foregroundStyle(isUnread ? .primary : .secondary)
                    .lineLimit(2)
                footer
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spokenText))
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

    /// The whole row in one sentence, for VoiceOver.
    private var spokenText: String {
        var parts: [String] = []
        if isUnread { parts.append(String(localized: .Messages.unread)) }
        if message.isSent { parts.append(String(localized: .Messages.sentTo(name: message.otherParty))) } else {
            parts.append(message.otherParty)
        }
        parts.append(summary)
        if let date = message.date { parts.append(date.formatted(.relative(presentation: .named))) }
        if let label = message.message.label, !label.title.isEmpty { parts.append(label.title) }
        parts += MessageIcon.icons(for: message.message).map { String(localized: $0.title) }
        if let rule = message.triage.rule { parts.append(String(localized: .Messages.rule(name: rule))) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The tint behind an unread message, in the shape of the selection.
struct UnreadBackground: View {
    let isUnread: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(.tint)
            .opacity(isUnread ? 0.1 : 0)
            .padding(.horizontal, 10)
            .padding(.vertical, 1)
    }
}

/// The age of a message in hours or days, with the full date as its help.
struct AgeText: View {
    let date: Date

    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(verbatim: MessageAge(of: date, now: context.date).text)
        }
        .monospacedDigit()
        .font(.callout)
        .foregroundStyle(.secondary)
        .help(date.formatted(date: .complete, time: .shortened))
    }
}

extension MessageAge {
    /// Both languages of the app abbreviate hours and days in the same way.
    var text: String {
        switch self {
        case .lessThanAnHour: "<1h"
        case .hours(let count): "\(count)h"
        case .days(let count): "\(count)d"
        }
    }
}

/// A label of the school. Its color only tints the background, so that the text stays readable on every
/// color, in light and dark mode.
struct LabelTag: View {
    let label: MessageLabel

    var body: some View {
        Text(verbatim: label.title)
            .lineLimit(1)
            .foregroundStyle(.primary)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .background((label.color.flatMap(Color.init(hex:)) ?? .secondary).opacity(0.28), in: .capsule)
    }
}

extension Color {
    /// A color that the server sends, such as "f03e3e".
    init?(hex: String) {
        let digits = hex.trimmingCharacters(in: .whitespaces).drop { $0 == "#" }
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = Int(digits, radix: 16) else { return nil }
        self.init(
            red: Double(value >> 16) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

/// What a message contains besides its text.
enum MessageIcon: Hashable {
    case images, videos, audio, files, poll, report, form, event, charge

    static func icons(for message: Message) -> [MessageIcon] {
        let counts: [(Int, MessageIcon)] = [
            (message.imagesCount, .images), (message.videosCount, .videos), (message.audiosCount, .audio),
            (message.filesCount, .files), (message.surveysCount, .poll), (message.reportsCount, .report),
            (message.formsCount, .form), (message.commitmentsCount, .event), (message.chargesCount, .charge),
        ]
        return counts.filter { $0.0 > 0 }.map(\.1)
    }

    var systemImage: String {
        switch self {
        case .images: "photo"
        case .videos: "video"
        case .audio: "mic"
        case .files: "paperclip"
        case .poll: "chart.bar"
        case .report: "list.clipboard"
        case .form: "checklist"
        case .event: "calendar"
        case .charge: "creditcard"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .images: .Messages.iconImages
        case .videos: .Messages.iconVideos
        case .audio: .Messages.iconAudio
        case .files: .Messages.iconFiles
        case .poll: .Messages.iconPoll
        case .report: .Messages.iconReport
        case .form: .Messages.iconForm
        case .event: .Messages.iconEvent
        case .charge: .Messages.iconCharge
        }
    }
}
