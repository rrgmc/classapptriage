import ClassApp
import Foundation
import Observation

/// Why a step of the sign-in failed.
public enum SignInProblem: Error, Equatable, Sendable {
    case noConnection
    /// The words of the server, in the language of the app.
    case server(String)
    /// The answer of the server makes no sense, or the server has a problem.
    case unexpectedAnswer
    /// The Keychain did not take the session.
    case keychain
    case storage
}

/// Signs in and out, and knows whether there is a session.
@MainActor @Observable
public final class AccountSession {
    public enum State: Equatable, Sendable {
        /// The saved session is still being read.
        case starting
        case signedOut
        /// The password was accepted and a one-time code was sent. `keepsMessages` is true when an expired
        /// session is being renewed.
        case needsCode(Contact, keepsMessages: Bool)
        case signedIn
        /// The server no longer accepts the session. The messages and the waiting changes are kept.
        case expired

        /// Whether the messages of the account can be shown.
        public var showsMessages: Bool {
            switch self {
            case .signedIn, .expired, .needsCode(_, keepsMessages: true): true
            case .starting, .signedOut, .needsCode(_, keepsMessages: false): false
            }
        }
    }

    /// A finished login with another account than the stored one.
    public struct Replacement: Equatable, Sendable {
        /// How many changes the server did not get yet. They would be lost.
        public var waitingChanges: Int
        let session: StoredSession
    }

    public private(set) var state = State.starting
    /// The account of the stored messages.
    public private(set) var account: StoredAccount?
    public private(set) var isWorking = false
    public private(set) var problem: SignInProblem?
    /// Set when a new code was sent on request.
    public private(set) var didResendCode = false
    /// Set when the person must confirm that the waiting changes of another account are lost.
    public private(set) var replacement: Replacement?

    /// The client of the session, or nil without one. It is the same during the whole session, because a
    /// client remembers which queries the server rejects.
    public private(set) var client: ClassAppClient?

    /// Runs after the state became ``State/signedIn``.
    var onSignIn: () -> Void = {}
    /// Deletes everything that belongs to the account.
    var eraseAccount: () async throws -> Void = {}

    private let tokenStore: any TokenStore
    private let store: MailStore
    private let settings: AppSettings
    private let anonymousClient: ClassAppClient

    init(tokenStore: any TokenStore, store: MailStore, settings: AppSettings, client: ClassAppClient) {
        self.tokenStore = tokenStore
        self.store = store
        self.settings = settings
        anonymousClient = client
    }

    /// Reads the saved session. Stored messages without a session mean that it has expired.
    func start() async {
        guard state == .starting else { return }
        let tokenStore = tokenStore
        // The Keychain may ask the person for permission, and does not return until then.
        let session = await Task.detached { try? tokenStore.load() }.value
        account = try? await store.account()
        if let session {
            if account == nil {
                // The database was replaced by an empty one.
                let stored = StoredAccount(userID: session.userID, login: session.login)
                try? await store.save(stored)
                account = stored
            }
            client = anonymousClient.withToken(session.accessToken)
            state = .signedIn
            onSignIn()
        } else {
            state = account == nil ? .signedOut : .expired
        }
    }

    // MARK: - Signing in

    /// Signs in with a password. The password is not kept.
    public func signIn(login: String, password: String) async {
        let contact = Contact(parsing: login)
        await run { [self] in
            let result = try await anonymousClient.logIn(contact, password: password)
            if result.requiresOTP {
                try await anonymousClient.sendCode(contact)
                state = .needsCode(contact, keepsMessages: state.showsMessages)
            } else {
                try await finish(result, contact: contact)
            }
        }
    }

    /// Finishes the sign-in with the one-time code. Codes can have letters. Spaces do not count.
    public func submit(code: String) async {
        guard case .needsCode(let contact, _) = state else { return }
        await run { [self] in
            let result = try await anonymousClient.logIn(contact, code: code.filter { !$0.isWhitespace })
            try await finish(result, contact: contact)
        }
    }

    public func resendCode() async {
        guard case .needsCode(let contact, _) = state else { return }
        await run { [self] in
            try await anonymousClient.sendCode(contact)
            didResendCode = true
        }
    }

    /// Goes back from the code to the password.
    public func startOver() {
        guard case .needsCode(_, let keepsMessages) = state, !isWorking else { return }
        problem = nil
        didResendCode = false
        state = keepsMessages ? .expired : .signedOut
    }

    /// Forgets the problem of the last step, such as when the person types again.
    public func dismissProblem() { problem = nil }

    /// Signs in with the other account after the person's answer, or drops that login.
    public func answerReplacement(_ accepted: Bool) async {
        guard let replacement else { return }
        self.replacement = nil
        if accepted {
            await run { [self] in try await begin(replacement.session, isOtherAccount: true) }
        } else if case .needsCode(_, let keepsMessages) = state {
            state = keepsMessages ? .expired : .signedOut
        }
    }

    private func finish(_ result: AuthResult, contact: Contact) async throws {
        guard let token = result.token else { throw SignInProblem.unexpectedAnswer }
        let session = StoredSession(
            accessToken: token, refreshToken: result.refreshToken, userID: result.userID, login: contact.address)
        guard let account, !account.isSame(as: session) else {
            return try await begin(session, isOtherAccount: false)
        }
        let waiting = try await store.waitingChanges().count
        if waiting > 0 {
            replacement = Replacement(waitingChanges: waiting, session: session)
        } else {
            try await begin(session, isOtherAccount: true)
        }
    }

    private func begin(_ session: StoredSession, isOtherAccount: Bool) async throws {
        if isOtherAccount { try await eraseAccount() }
        let tokenStore = tokenStore
        do {
            try await Task.detached { try tokenStore.save(session) }.value
        } catch {
            throw SignInProblem.keychain
        }
        let stored = StoredAccount(
            userID: session.userID, fullname: isOtherAccount ? "" : account?.fullname ?? "", login: session.login)
        try await store.save(stored)
        account = stored
        settings.lastLogin = session.login
        client = anonymousClient.withToken(session.accessToken)
        didResendCode = false
        state = .signedIn
        onSignIn()
    }

    private func run(_ step: () async throws -> Void) async {
        if isWorking { return }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        do {
            try await step()
        } catch {
            problem = SignInProblem(error)
        }
    }

    // MARK: - Signing out

    /// The server rejected the session. The person has to sign in again.
    func expire() {
        guard state == .signedIn else { return }
        client = nil
        state = .expired
        let tokenStore = tokenStore
        Task.detached { try? tokenStore.clear() }
    }

    /// Records the name that the server has for the account.
    func update(fullname: String, userID: Int) async throws {
        guard var changed = account, !fullname.isEmpty else { return }
        changed.fullname = fullname
        if changed.userID == 0 { changed.userID = userID }
        if changed == account { return }
        try await store.save(changed)
        account = changed
    }

    /// Forgets the session and deletes everything that belongs to the account.
    func signOut() async throws {
        isWorking = true
        defer { isWorking = false }
        client = nil
        state = .signedOut
        account = nil
        problem = nil
        replacement = nil
        let tokenStore = tokenStore
        // Both must be tried, whatever happens to the other.
        let cleared = await Task.detached { Result { try tokenStore.clear() } }.value
        try await eraseAccount()
        try cleared.get()
    }
}

extension StoredAccount {
    /// The same person can sign in with an email address or a phone number, so the user id counts.
    fileprivate func isSame(as session: StoredSession) -> Bool {
        if userID != 0, session.userID != 0 { return userID == session.userID }
        return login.caseInsensitiveCompare(session.login) == .orderedSame
    }
}

extension SignInProblem {
    init(_ error: any Error) {
        switch error {
        case let problem as SignInProblem: self = problem
        case let error as ClassAppError:
            switch error {
            case .network: self = .noConnection
            case .graphQL(let errors, _), .unauthorized(let errors):
                let message = errors.map(\.message).filter { !$0.isEmpty }.joined(separator: "\n")
                self = message.isEmpty ? .unexpectedAnswer : .server(message)
            case .httpStatus, .invalidResponse, .decoding, .notFound, .invalidArgument: self = .unexpectedAnswer
            }
        case is StorageError: self = .storage
        default: self = .unexpectedAnswer
        }
    }
}
