import ClassApp
import Observation
import TriageKit

/// A tab of the app. None of them is an action.
enum AppTab: String, Hashable, CaseIterable {
    case important
    case routine
    case moments
    case search

    init(_ kind: MailboxKind) {
        switch kind {
        case .important: self = .important
        case .routine: self = .routine
        case .moments: self = .moments
        }
    }

    /// The mailbox that the tab shows. Nil for the search, which looks at all of them.
    var kind: MailboxKind? { MailboxKind(rawValue: rawValue) }
}

/// The state of the screens: the tab, the inbox that all tabs show, and the open sheets.
@Observable
final class MainScreenModel {
    let services: TriageServices
    /// Whether the messages are invented, so that none of them has a page on the web.
    let isDemo: Bool

    /// The tab and the inbox are remembered for the next start.
    var tab = AppTab.important {
        didSet { if tab != oldValue { remember() } }
    }
    var inboxID: Int? {
        didSet { if inboxID != oldValue { remember() } }
    }

    /// Whether the sheet to renew an expired session is open.
    var isSigningIn = false
    var isInSettings = false

    init(services: TriageServices, isDemo: Bool = false) {
        self.services = services
        self.isDemo = isDemo
    }

    var inbox: InboxContents? { inboxID.flatMap { services.library.inbox($0) } }

    /// Selects an inbox that exists.
    func followLibrary() {
        let library = services.library
        guard library.isLoaded, inbox == nil else { return }
        if let remembered = services.settings.selectedMailbox, library.inbox(remembered.inboxID) != nil {
            inboxID = remembered.inboxID
            tab = AppTab(remembered.kind)
        } else {
            inboxID = library.inboxes.first?.id
            tab = .important
        }
    }

    private func remember() {
        guard let inboxID, let kind = tab.kind else { return }
        services.settings.selectedMailbox = Mailbox(inboxID: inboxID, kind: kind)
    }
}
