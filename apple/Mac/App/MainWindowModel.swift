import ClassApp
import ClassAppTriage
import Observation
import SwiftUI
import TriageKit

/// The state of the main window: what is selected and what is open.
@Observable
final class MainWindowModel {
    let services: TriageServices
    /// Whether the messages are invented, so that none of them has a page on the web.
    let isDemo: Bool
    let reader: MessageReader
    let preview: FilePreview
    let search: SearchModel
    let moments: MomentsModel
    let sharing: SharingModel
    let actions: ActionsModel

    /// The selected mailbox. It is remembered for the next start.
    var mailbox: Mailbox? {
        didSet {
            guard mailbox != oldValue else { return }
            services.settings.selectedMailbox = mailbox
            search.end()
            selection = []
            moments.selection = nil
        }
    }

    /// The selected messages. A single one is open in the reading pane.
    var selection: Set<MessageKey> = [] {
        didSet {
            guard selection != oldValue else { return }
            preview.close()
            reader.open(selection.count == 1 ? selection.first : nil)
        }
    }

    /// Whether the sheet to renew an expired session is open.
    var isSigningIn = false
    /// Whether the question before logging out is open.
    var isLoggingOut = false
    /// The rule that is made from messages, while its editor is open.
    var ruleDraft: RuleDraft?

    init(services: TriageServices, isDemo: Bool = false) {
        self.services = services
        self.isDemo = isDemo
        reader = services.makeReader()
        search = SearchModel(store: services.store)
        preview = FilePreview(files: services.files)
        moments = MomentsModel(files: services.files, preview: preview)
        sharing = SharingModel(services: services)
        actions = ActionsModel(services: services)
        actions.screen = self
        services.sync.afterSync { [weak self] report in
            if report.problem == nil { self?.reader.retry() }
            self?.momentsFeed?.refresh()
        }
        services.library.afterReload { [weak self] in self?.followLibrary() }
        followLibrary()
    }

    /// The inbox of the selected mailbox.
    var inbox: InboxContents? { mailbox.flatMap { services.library.inbox($0.inboxID) } }

    /// The messages of the list, in its order.
    var messages: [ListedMessage] {
        guard let mailbox, let inbox else { return [] }
        return search.results(in: inbox, kind: mailbox.kind)
    }

    /// The selected messages in the order of the list. Commands act on them.
    var selectedMessages: [ListedMessage] { messages.filter { selection.contains($0.key) } }

    /// Selects a mailbox that exists, and drops messages that are gone from the selection.
    private func followLibrary() {
        let library = services.library
        guard library.isLoaded else { return }
        if inbox == nil {
            let remembered = services.settings.selectedMailbox.flatMap { mailbox in
                library.inbox(mailbox.inboxID) != nil && mailbox.kind.isAvailable ? mailbox : nil
            }
            mailbox = remembered ?? library.inboxes.first.map { Mailbox(inboxID: $0.id, kind: .important) }
        }
        let remaining = selection.filter { library.message($0) != nil }
        if remaining != selection { selection = remaining }
    }

    /// Shows another mailbox of the same inbox.
    func show(_ kind: MailboxKind) {
        guard let inboxID = mailbox?.inboxID else { return }
        mailbox = Mailbox(inboxID: inboxID, kind: kind)
    }

    /// Shows a message in its mailbox.
    func open(_ key: MessageKey) {
        guard let message = services.library.message(key) else { return }
        search.end()
        mailbox = Mailbox(inboxID: key.inboxID, kind: message.triage.category == .routine ? .routine : .important)
        selection = [key]
    }
}

extension FocusedValues {
    /// The main window while it is in front and shows messages. Commands that need it are dimmed without it.
    @Entry var mainWindow: MainWindowModel?
}
