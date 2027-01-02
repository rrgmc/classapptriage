import ClassApp
import Foundation

/// What the app gets from outside. Tests and invented data replace parts of it.
public struct TriageEnvironment {
    /// Where the app keeps its files.
    public var folder: URL
    public var defaults: UserDefaults
    public var tokenStore: any TokenStore
    public var clientConfiguration: ClassAppClient.Configuration
    public var session: URLSession
    public var fileSession: URLSession
    public var connection: any ConnectionMonitor
    /// Where the files are that other apps get. They are deleted at each start.
    public var sharedFilesFolder = URL.temporaryDirectory.appending(path: "Shared")
    /// Says when a held deletion is sent.
    public var clock: any AppClock
    /// Where the app learns about its newer versions. Without it, the app never looks for one.
    public var updates: AppUpdates.Source?

    public init(
        folder: URL, defaults: UserDefaults = .standard, tokenStore: any TokenStore,
        clientConfiguration: ClassAppClient.Configuration = .init(),
        session: URLSession = ClassAppClient.defaultSession, fileSession: URLSession = FileCache.defaultSession,
        connection: any ConnectionMonitor = NetworkConnectionMonitor(), clock: any AppClock = SystemClock()
    ) {
        self.folder = folder
        self.defaults = defaults
        self.tokenStore = tokenStore
        self.clientConfiguration = clientConfiguration
        self.session = session
        self.fileSession = fileSession
        self.connection = connection
        self.clock = clock
    }
}

/// The parts of the app that have no screens, connected to each other.
@MainActor
public final class TriageServices {
    public let settings: AppSettings
    public let rules: RulesStore
    public let store: MailStore
    public let files: FileCache
    public let account: AccountSession
    public let library: MailLibrary
    /// Changes messages, and sends the changes.
    public let changes: ChangeDelivery
    public let sync: SyncController
    public let moments: MomentsLibrary
    public let polls: PollsLibrary
    public let sharedFiles: SharedFiles
    /// Newer versions of the app.
    public let updates: AppUpdates

    public init(_ environment: TriageEnvironment) {
        // Everything in this folder belongs to the account and is deleted on logout.
        let accountFolder = environment.folder.appending(path: "Account")
        settings = AppSettings(defaults: environment.defaults)
        rules = RulesStore(folder: environment.folder.appending(path: "Rules"))
        store = MailStore(folder: accountFolder.appending(path: "Mail"))
        files = FileCache(folder: accountFolder.appending(path: "Files"), session: environment.fileSession)
        account = AccountSession(
            tokenStore: environment.tokenStore, store: store, settings: settings,
            client: ClassAppClient(configuration: environment.clientConfiguration, session: environment.session))
        library = MailLibrary(store: store, rules: rules)
        changes = ChangeDelivery(store: store, account: account, clock: environment.clock)
        sync = SyncController(
            engine: SyncEngine(store: store, files: files, changes: changes),
            account: account, settings: settings, connection: environment.connection)
        let context = OnlineContext(store: store, account: account, sync: sync)
        moments = MomentsLibrary(context: context, files: files)
        polls = PollsLibrary(context: context)
        sharedFiles = SharedFiles(folder: environment.sharedFilesFolder, cache: files)
        updates = AppUpdates(settings: settings, source: environment.updates)

        account.onSignIn = { [weak self] in self?.sync.sync(again: true) }
        account.eraseAccount = { [weak self] in try await self?.eraseAccount() }
    }

    /// Reads what is stored, and starts the first sync, unless the app decides itself when that happens.
    public func start(syncing: Bool = true) async {
        await sharedFiles.removeAll()
        await library.start()
        await changes.start(sync)
        sync.start()
        await account.start()
        if syncing { sync.sync() }
    }

    /// A model for a window that shows a message.
    public func makeReader() -> MessageReader { MessageReader(store: store, library: library, account: account, changes: changes) }

    /// Loads more of the older messages of an inbox.
    public func loadOlderMessages(inboxID: Int) async {
        guard let inbox = library.inbox(inboxID) else { return }
        let count = inbox.important.count + inbox.routine.count + settings.messagesToLoad
        try? await store.setWantedMessages(count, inboxID: inboxID)
        sync.sync(again: true)
    }

    /// Changes how many messages are loaded, and loads them.
    public func setMessagesToLoad(_ count: Int) async {
        settings.messagesToLoad = count
        try? await store.forgetWantedMessages()
        sync.sync(again: true)
    }

    /// Signs out, and deletes everything that belongs to the account. The rules and the settings of the
    /// app stay.
    public func signOut() async throws { try await account.signOut() }

    private func eraseAccount() async throws {
        await changes.stop()
        await sync.stop()
        sync.reset()
        moments.reset()
        polls.reset()
        await sharedFiles.removeAll()
        settings.forgetAccount()
        // Each part is tried, whatever happens to the other.
        var problem: (any Error)?
        do { try await files.removeAll() } catch { problem = error }
        do { try await store.eraseAll() } catch { problem = error }
        await library.reload()
        if let problem { throw problem }
    }
}
