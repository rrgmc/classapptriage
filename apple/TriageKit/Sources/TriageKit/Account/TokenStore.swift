import Foundation
import Security
import os

/// What a login gives the app. It is kept only in the Keychain.
public struct StoredSession: Hashable, Sendable, Codable {
    public var accessToken: String
    public var refreshToken: String?
    public var userID: Int
    /// The email address or phone number that the person signed in with.
    public var login: String

    public init(accessToken: String, refreshToken: String? = nil, userID: Int, login: String) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.userID = userID
        self.login = login
    }
}

/// Keeps the session between two starts of the app.
public protocol TokenStore: Sendable {
    func load() throws -> StoredSession?
    func save(_ session: StoredSession) throws
    func clear() throws
}

public struct KeychainError: Error, Equatable {
    public var status: OSStatus

    public init(status: OSStatus) { self.status = status }

    /// The device was not unlocked since its restart. The files of the app cannot be read then either.
    public var needsUnlock: Bool { status == errSecInteractionNotAllowed }
}

/// Keeps the session in the Keychain of this device. It is not synchronized with other devices.
///
/// An app with a provisioning profile uses the data protection keychain. Other builds of the Mac app,
/// such as one that is signed ad hoc, may not, and use the login keychain.
public struct KeychainTokenStore: TokenStore {
    private let service: String
    private let account = "session"

    /// `service` names the entry. Builds with different bundle IDs use different ones.
    public init(service: String) { self.service = service }

    private func query(protected: Bool) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: protected,
        ]
    }

    /// Tries the data protection keychain first, and then the login keychain when this build may not use
    /// the first one. Without the entitlement, reading only says that nothing was found.
    private func attempt(_ call: (_ query: [String: Any]) -> OSStatus) -> OSStatus {
        let status = call(query(protected: true))
        #if os(macOS)
            if [errSecMissingEntitlement, errSecItemNotFound].contains(status) { return call(query(protected: false)) }
        #endif
        return status
    }

    public func load() throws -> StoredSession? {
        var result: CFTypeRef?
        let status = attempt { query in
            let query = query.merging([kSecReturnData as String: true]) { $1 }
            return SecItemCopyMatching(query as CFDictionary, &result)
        }
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
        return (result as? Data).flatMap { try? JSONDecoder().decode(StoredSession.self, from: $0) }
    }

    public func save(_ session: StoredSession) throws {
        let data = try JSONEncoder().encode(session)
        let status = attempt { query in
            let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
            guard status == errSecItemNotFound else { return status }
            let item = query.merging([
                kSecValueData as String: data,
                // The app also checks for messages while the screen is locked.
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ]) { $1 }
            return SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    public func clear() throws {
        let status = attempt { SecItemDelete($0 as CFDictionary) }
        guard [errSecSuccess, errSecItemNotFound].contains(status) else { throw KeychainError(status: status) }
    }
}

/// Keeps the session in memory only, for tests and invented data.
public final class MemoryTokenStore: TokenStore {
    private let session: OSAllocatedUnfairLock<StoredSession?>

    public init(_ session: StoredSession? = nil) { self.session = OSAllocatedUnfairLock(initialState: session) }

    public func load() -> StoredSession? { session.withLock { $0 } }
    public func save(_ session: StoredSession) { self.session.withLock { $0 = session } }
    public func clear() { session.withLock { $0 = nil } }
}
