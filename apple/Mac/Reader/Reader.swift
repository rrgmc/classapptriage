import ClassApp
import SwiftUI
import TriageKit

/// The reading pane.
struct Reader: View {
    let window: MainWindowModel
    private var reader: MessageReader { window.reader }

    var body: some View {
        if window.selection.count > 1 {
            ContentUnavailableView(.Reader.selected(count: window.selection.count), systemImage: "envelope.badge")
        } else if let message = reader.listed, let inbox = window.services.library.inbox(message.key.inboxID)?.inbox {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    MessageHeader(content: .init(message: message, detail: reader.detail, inbox: inbox))
                    Divider()
                    if let detail = reader.detail {
                        MessageContent(window: window, message: message, detail: detail, messageBody: reader.body)
                    } else {
                        MissingContent(window: window)
                    }
                }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            // A new message starts at its top.
            .id(message.key)
        } else {
            ContentUnavailableView(.Reader.noSelection, systemImage: "envelope")
        }
    }
}

/// Everything below the header.
private struct MessageContent: View {
    let window: MainWindowModel
    let message: ListedMessage
    let detail: MessageDetail
    let messageBody: MessageBody

    var body: some View {
        let owner = FileOwner.message(message.key)
        let reports = detail.reports.filter { !$0.results.isEmpty }
        let files = detail.medias.compactMap { Attachment($0, owner: owner) }
        let notices = MissingPart.parts(of: message.message, messageBody: messageBody)

        ForEach(Array(messageBody.parts.enumerated()), id: \.offset) { _, part in
            switch part {
            case .text(let text): BodyText(text: text)
            case .picture(let picture): BodyPictureView(window: window, picture: picture, owner: owner)
            }
        }
        if messageBody.isEmpty, reports.isEmpty, files.isEmpty, notices.isEmpty, message.message.surveysCount == 0 {
            Text(.Reader.empty)
                .foregroundStyle(.secondary)
        }
        ForEach(reports) { ReportCard(report: $0) }
        PollsSection(window: window, message: message)
        ForEach(notices, id: \.self) { MissingPartNotice(part: $0, key: message.key) }
        if !files.isEmpty { AttachmentsSection(window: window, attachments: files) }
    }
}

/// Stands in for a message that is not on this device.
private struct MissingContent: View {
    let window: MainWindowModel

    var body: some View {
        if case .unavailable(let problem) = window.reader.phase {
            VStack(alignment: .leading, spacing: 12) {
                Label { Text(plain: text(for: problem)) } icon: {
                    Image(systemName: problem == .noConnection ? "wifi.slash" : "exclamationmark.triangle")
                }
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if problem == .sessionExpired {
                    Button(.Reader.signIn) { window.isSigningIn = true }
                } else {
                    Button(.Reader.tryAgain) { window.reader.retry() }
                }
            }
        } else {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity)
        }
    }

    private func text(for problem: SyncProblem) -> LocalizedStringResource {
        switch problem {
        case .noConnection: .Reader.unavailableOffline
        case .sessionExpired: .Reader.unavailableExpired
        case .server(let message): .Reader.unavailableServer(message: message)
        case .unexpectedAnswer, .storage: .Reader.unavailable
        }
    }
}

// MARK: - Header

struct MessageHeader: View {
    struct Content {
        var title: String
        var sender: String
        var picture: RemoteFile?
        var recipients: MessageRecipients?
        var date: Date?
        var label: MessageLabel?

        /// Uses the list until the full message is there.
        init(message: ListedMessage, detail: MessageDetail?, inbox: ViewerEntity) {
            let subject = detail?.subject?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            title = subject.isEmpty ? message.message.summary : subject
            let entity = detail?.entity ?? message.message.entity
            sender = entity?.fullname ?? ""
            picture = entity?.picture?.uri.flatMap(URL.init(string:)).map {
                RemoteFile(url: $0, name: "picture", owner: .people)
            }
            recipients = detail.flatMap { MessageRecipients(of: $0, inbox: inbox) }
            date = detail?.sentAt ?? detail?.created ?? message.date
            label = [detail?.label, message.message.label].compactMap(\.self).first { !$0.title.isEmpty }
        }
    }

    let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: content.title)
                .font(.title2.weight(.semibold))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 12) {
                PersonPicture(name: content.sender, picture: content.picture)
                // In a narrow window, the date goes below the names.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top) {
                        names.lineLimit(1).fixedSize()
                        Spacer(minLength: 16)
                        VStack(alignment: .trailing, spacing: 4) { dateAndLabel }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        names
                        dateAndLabel
                    }
                }
            }
        }
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: content.sender)
                .fontWeight(.medium)
                .textSelection(.enabled)
            if let recipients = content.recipients {
                Text(
                    plain: recipients.others == 0
                        ? .Reader.to(names: recipients.names)
                        : .Reader.toMore(names: recipients.names, count: recipients.others)
                )
                .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var dateAndLabel: some View {
        if let date = content.date {
            Text(date, format: .dateTime.day().month(.abbreviated).year().hour().minute())
                .foregroundStyle(.secondary)
        }
        if let label = content.label { LabelTag(label: label).font(.caption) }
    }
}

/// The picture of a person or, without one, the initials.
struct PersonPicture: View {
    let name: String
    let picture: RemoteFile?

    var body: some View {
        FilePicture(file: picture) { image, _ in
            image.resizable().scaledToFill()
        } placeholder: { _ in
            Text(verbatim: initials(of: name))
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary)
        }
        .frame(width: 36, height: 36)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}
