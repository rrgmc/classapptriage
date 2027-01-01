import ClassApp
import SwiftUI
import TriageKit

/// A report of the school: rows of a name and its values.
struct ReportCard: View {
    let report: Report

    var body: some View {
        GroupBox {
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 8) {
                ForEach(Array(report.results.enumerated()), id: \.offset) { index, result in
                    if index > 0 { Divider() }
                    GridRow {
                        Text(verbatim: result.name)
                            .foregroundStyle(.secondary)
                        Text(verbatim: result.displayValue)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(8)
        } label: {
            Label { Text(verbatim: report.name) } icon: { Image(systemName: "list.clipboard") }
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// A part of a message that this app cannot show.
enum MissingPart: Hashable {
    case known(UnsupportedContent)
    /// Something inside the text.
    case unknown

    static func parts(of message: Message, messageBody: MessageBody) -> [MissingPart] {
        let known = UnsupportedContent.of(message, showsPolls: PollsFeature.isAvailable).map(MissingPart.known)
        if !known.isEmpty { return known }
        // The place of a poll in the text can hold an unknown object.
        return messageBody.hasUnknownObjects && message.surveysCount == 0 ? [.unknown] : []
    }

    var title: LocalizedStringResource {
        switch self {
        case .known(.poll): .Messages.iconPoll
        case .known(.form): .Messages.iconForm
        case .known(.event): .Messages.iconEvent
        case .known(.charge): .Messages.iconCharge
        case .unknown: .Reader.unknownPart
        }
    }

    var systemImage: String {
        switch self {
        case .known(.poll): MessageIcon.poll.systemImage
        case .known(.form): MessageIcon.form.systemImage
        case .known(.event): MessageIcon.event.systemImage
        case .known(.charge): MessageIcon.charge.systemImage
        case .unknown: "questionmark.square.dashed"
        }
    }
}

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

extension MessageKey {
    /// The page of the message in the ClassApp web app.
    var webURL: URL { ClassAppClient.messageWebURL(entityID: inboxID, messageID: messageID) }
}
