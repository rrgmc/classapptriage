import Foundation
import Observation

/// How often the app asks the server for messages by itself.
public enum CheckInterval: Int, CaseIterable, Sendable, Identifiable {
    case fiveMinutes = 5
    case fifteenMinutes = 15
    case thirtyMinutes = 30
    case oneHour = 60
    case never = 0

    public var id: Int { rawValue }
    /// Nil when the app only checks at other occasions, such as when it starts.
    public var seconds: TimeInterval? { rawValue == 0 ? nil : TimeInterval(rawValue * 60) }
}

/// One of the lists that the sidebar offers.
public enum MailboxKind: String, Hashable, Sendable, Codable, CaseIterable {
    case important
    case routine
    case moments
}

/// A list of one inbox.
public struct Mailbox: Hashable, Sendable, Codable {
    public var inboxID: Int
    public var kind: MailboxKind

    public init(inboxID: Int, kind: MailboxKind) {
        self.inboxID = inboxID
        self.kind = kind
    }
}

/// The settings and what the app remembers between two starts, in the user defaults.
///
/// A feature with more settings adds an extension in a file of its own, with ``value(_:default:)`` and
/// ``set(_:for:)``.
@MainActor @Observable
public final class AppSettings {
    @ObservationIgnored private let defaults: UserDefaults
    /// Changes with every setting, so that views notice.
    private var revision = 0

    public init(defaults: UserDefaults) { self.defaults = defaults }

    public func value<Value>(_ key: String, default fallback: Value) -> Value {
        _ = revision
        return defaults.object(forKey: key) as? Value ?? fallback
    }

    /// Stores a value of a property list type. Nil goes back to the default.
    public func set(_ value: Any?, for key: String) {
        defaults.set(value, forKey: key)
        revision += 1
    }

    public static let messageCounts = [50, 100, 200, 500, 1000]

    /// How many of the newest messages of each inbox are loaded.
    public var messagesToLoad: Int {
        get { value("messagesToLoad", default: 200) }
        set { set(newValue, for: "messagesToLoad") }
    }

    public var checkInterval: CheckInterval {
        get { CheckInterval(rawValue: value("checkInterval", default: 15)) ?? .fifteenMinutes }
        set { set(newValue.rawValue, for: "checkInterval") }
    }

    /// The email address or phone number of the last sign-in, to fill in the form.
    public var lastLogin: String {
        get { value("lastLogin", default: "") }
        set { set(newValue, for: "lastLogin") }
    }

    /// The mailbox that was open last.
    public var selectedMailbox: Mailbox? {
        get {
            let data: Data? = value("selectedMailbox", default: nil)
            return data.flatMap { try? JSONDecoder().decode(Mailbox.self, from: $0) }
        }
        set { set(newValue.flatMap { try? JSONEncoder().encode($0) }, for: "selectedMailbox") }
    }

    /// Forgets what belongs to the account. The other settings stay.
    func forgetAccount() {
        lastLogin = ""
        selectedMailbox = nil
    }
}
