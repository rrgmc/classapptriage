import ClassApp
import Foundation
import TriageKit

/// What the header of an open message says.
struct MessageHeaderContent {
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
        picture = entity.flatMap(RemoteFile.init(pictureOf:))
        recipients = detail.flatMap { MessageRecipients(of: $0, inbox: inbox) }
        date = detail?.sentAt ?? detail?.created ?? message.date
        label = [detail?.label, message.message.label].compactMap(\.self).first { !$0.title.isEmpty }
    }

    /// The line with the recipients.
    var recipientsText: LocalizedStringResource? {
        recipients.map {
            $0.others == 0 ? .Reader.to(names: $0.names) : .Reader.toMore(names: $0.names, count: $0.others)
        }
    }
}
