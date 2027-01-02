import ClassApp
import SwiftUI
import TriageKit

/// The message that a tab has open.
struct MessageScreen: View {
    let screen: MainScreenModel
    let reading: ReadingModel
    private var reader: MessageReader { reading.reader }
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        if let message = reader.listed, let inbox = screen.services.library.inbox(message.key.inboxID)?.inbox {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    MessageHeader(content: .init(message: message, detail: reader.detail, inbox: inbox))
                    Divider()
                    if let detail = reader.detail {
                        MessageContent(
                            screen: screen, preview: reading.preview, message: message, detail: detail,
                            messageBody: reader.body)
                    } else {
                        MissingContent(reader: reader) { screen.isSigningIn = true }
                    }
                }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(.horizontal)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            // A new message starts at its top.
            .id(message.key)
            .toolbar { MessageToolbar(screen: screen, message: message) }
        } else if width == .regular {
            ContentUnavailableView(.Reader.noSelection, systemImage: "envelope")
        } else {
            // A narrow window only shows this while it goes back to the list, such as after a deletion.
            Color.clear
        }
    }
}

/// Everything below the header. Each feature has one line here, in the order of the Mac app.
private struct MessageContent: View {
    let screen: MainScreenModel
    let preview: FilePreview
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
            case .picture(let picture): BodyPictureView(preview: preview, picture: picture, owner: owner)
            }
        }
        if messageBody.isEmpty, reports.isEmpty, files.isEmpty, notices.isEmpty, message.message.surveysCount == 0 {
            Text(.Reader.empty).foregroundStyle(.secondary)
        }
        ForEach(reports) { ReportCard(report: $0) }
        PollsSection(services: screen.services, message: message, opensWeb: !screen.isDemo) { screen.isSigningIn = true }
            .buttonStyle(.bordered)
        if !notices.isEmpty { MissingPartsNotice(parts: notices, key: message.key, opensWeb: !screen.isDemo) }
        if !files.isEmpty { AttachmentsSection(preview: preview, attachments: files) }
    }
}

/// Stands in for a message that is not on this device.
private struct MissingContent: View {
    let reader: MessageReader
    /// Asks for the password again.
    let signIn: () -> Void
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var hasLargestLetters

    var body: some View {
        if case .unavailable(let problem) = reader.phase {
            VStack(alignment: .leading, spacing: 12) {
                Label { Text(plain: problem.missingMessageText) } icon: {
                    // The largest letters need its place.
                    if !hasLargestLetters {
                        Image(systemName: problem == .noConnection ? "wifi.slash" : "exclamationmark.triangle")
                    }
                }
                .foregroundStyle(.secondary)
                Group {
                    if problem == .sessionExpired {
                        Button(.Reader.signIn, action: signIn)
                    } else {
                        Button(.Reader.tryAgain) { reader.retry() }
                    }
                }
                .buttonStyle(.bordered)
            }
            .onAppear {
                AccessibilityNotification.Announcement(String(localized: problem.missingMessageText)).post()
            }
        } else {
            ProgressView().frame(maxWidth: .infinity)
        }
    }
}
