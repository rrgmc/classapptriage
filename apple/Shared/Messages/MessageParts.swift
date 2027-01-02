import ClassApp
import ClassAppTriage
import SwiftUI
import TriageKit

extension ListedMessage {
    /// What a list shows of the text.
    var summary: String { message.summary.isEmpty ? String(localized: .Messages.noSummary) : message.summary }

    /// The whole row in one sentence, for VoiceOver.
    var spokenText: String {
        var parts: [String] = []
        if isRead == false { parts.append(String(localized: .Messages.unread)) }
        if isSent { parts.append(String(localized: .Messages.sentTo(name: otherParty))) } else {
            parts.append(otherParty)
        }
        parts.append(summary)
        if let date { parts.append(date.formatted(.relative(presentation: .named))) }
        if let label = message.label, !label.title.isEmpty { parts.append(label.title) }
        parts += MessageIcon.icons(for: message).map { String(localized: $0.title) }
        if let rule = triage.rule { parts.append(String(localized: .Messages.rule(name: rule))) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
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
