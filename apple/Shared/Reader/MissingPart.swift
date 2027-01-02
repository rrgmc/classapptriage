import ClassApp
import Foundation
import TriageKit

/// A part of a message that this app cannot show.
enum MissingPart: Hashable {
    case known(UnsupportedContent)
    /// Something inside the text.
    case unknown

    /// Each app says with its own `PollsFeature` whether it shows polls.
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

extension MessageKey {
    /// The page of the message in the ClassApp web app.
    var webURL: URL { ClassAppClient.messageWebURL(entityID: inboxID, messageID: messageID) }
}

extension SyncProblem {
    /// Why a message that was opened is not there.
    var missingMessageText: LocalizedStringResource {
        switch self {
        case .noConnection: .Reader.unavailableOffline
        case .sessionExpired: .Reader.unavailableExpired
        case .server(let message): .Reader.unavailableServer(message: message)
        case .unexpectedAnswer, .storage: .Reader.unavailable
        }
    }
}
