import ClassApp
import ClassAppTriage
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

/// The state of the screens: the tab, the inbox that all tabs show, the open messages and the open sheets.
@Observable
final class MainScreenModel {
    let services: TriageServices
    /// Whether the messages are invented, so that none of them has a page on the web.
    let isDemo: Bool
    /// What the tabs with messages have open, with one for each.
    let readings: [AppTab: ReadingModel]
    let moments: MomentsModel
    let sharing: SharingModel
    let actions: ActionsModel
    let search: SearchModel

    /// The tab and the inbox are remembered for the next start.
    var tab = AppTab.important {
        didSet {
            guard tab != oldValue else { return }
            remember()
            endSelection()
            retryMessage()
        }
    }
    var inboxID: Int? {
        didSet {
            guard inboxID != oldValue else { return }
            remember()
            endSelection()
            closeContent()
        }
    }

    /// Whether the sheet to renew an expired session is open.
    var isSigningIn = false
    var isInSettings = false
    /// The rule that is made from a message, while its editor is open.
    var ruleDraft: RuleDraft?
    /// Whether the app says that the message of a notification does not exist anymore.
    var isMessageGone = false

    init(services: TriageServices, isDemo: Bool = false) {
        self.services = services
        self.isDemo = isDemo
        readings = [
            .important: ReadingModel(services: services),
            .routine: ReadingModel(services: services),
            .search: ReadingModel(services: services),
        ]
        moments = MomentsModel(files: services.files, preview: FilePreview(files: services.files))
        sharing = SharingModel(services: services)
        actions = ActionsModel(services: services)
        search = SearchModel(store: services.store)
        actions.screen = self
        services.sync.afterSync { [weak self] report in
            // Without a person, no message may open: it would count as read.
            guard let self, services.sync.loadsContents else { return }
            if report.problem == nil { retryMessage() }
            if tab == .moments { momentsFeed?.refresh() }
        }
        services.library.afterReload { [weak self] in self?.followLibrary() }
        followLibrary()
    }

    var inbox: InboxContents? { inboxID.flatMap { services.library.inbox($0) } }

    /// The messages that the list of a tab shows, in its order.
    func messages(in tab: AppTab) -> [ListedMessage] {
        guard let inbox else { return [] }
        if let kind = tab.kind { return inbox.messages(in: kind) }
        // A search looks at Important and Routine.
        return search.isActive ? search.results(in: inbox, kind: .important) : []
    }

    /// What the tab in front has open.
    var reading: ReadingModel? { readings[tab] }

    /// Shows a message in the tab of its mailbox.
    func open(_ key: MessageKey) {
        guard let message = services.library.message(key) else { return }
        inboxID = key.inboxID
        tab = message.triage.category == .routine ? .routine : .important
        reading?.key = key
    }

    /// Closes what is open from an inbox: messages, a moment, a rule that is being made, and what is being shared.
    private func closeContent() {
        for reading in readings.values { reading.key = nil }
        moments.selection = nil
        ruleDraft = nil
        sharing.cancel()
    }

    /// Ends the selection of several messages.
    func endSelection() {
        for reading in readings.values { reading.selected = nil }
    }

    /// Closes everything after a logout, so that the next session starts without an open sheet. The tabs themselves
    /// cannot tell: they also disappear behind something that fills the screen.
    func followAccount() async {
        let account = services.account
        var hadMessages = false
        for await hasMessages in observedValues({ account.state.showsMessages }) {
            if hadMessages, !hasMessages { reset() }
            hadMessages = hasMessages
        }
    }

    /// Forgets what the screens show.
    func reset() {
        isSigningIn = false
        isInSettings = false
        isMessageGone = false
        endSelection()
        closeContent()
        search.end()
        // No text of a message stays in the memory.
        Task { await search.run(in: nil) }
    }

    /// Loads a message that could not be loaded before. Only the one in front, because it then counts as read.
    private func retryMessage() { reading?.reader.retry() }

    /// Selects an inbox that exists, and closes messages that are gone.
    private func followLibrary() {
        let library = services.library
        guard library.isLoaded else { return }
        for reading in readings.values {
            if let key = reading.key, library.message(key) == nil { reading.key = nil }
        }
        guard inbox == nil else { return }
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
