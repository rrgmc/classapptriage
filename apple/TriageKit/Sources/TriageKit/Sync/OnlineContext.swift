import ClassApp

/// What a function that needs the server uses: the session, the store and the state of the connection.
@MainActor
struct OnlineContext {
    let store: MailStore
    let account: AccountSession
    let sync: SyncController

    var isOnline: Bool { sync.isOnline }

    func client() throws -> ClassAppClient {
        guard let client = account.client else { throw SyncProblem.sessionExpired }
        return client
    }

    /// Says why a request failed. When the session has expired, the account learns it too.
    func problem(_ error: any Error) -> SyncProblem {
        let problem = SyncProblem(error)
        if problem == .sessionExpired { account.expire() }
        return problem
    }
}
