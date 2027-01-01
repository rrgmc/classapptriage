import ClassApp
import SwiftUI
import TriageKit

extension ViewerEntity {
    /// The name, and whether the school has disabled it.
    var title: String { disabled ? String(localized: .Mailboxes.disabledInbox(name: fullname)) : fullname }
}

extension MailboxKind {
    var title: LocalizedStringResource {
        switch self {
        case .important: .Mailboxes.important
        case .routine: .Mailboxes.routine
        case .moments: .Mailboxes.moments
        }
    }

    var systemImage: String {
        switch self {
        case .important: "exclamationmark.bubble"
        case .routine: "tray"
        case .moments: "photo.on.rectangle"
        }
    }
}
