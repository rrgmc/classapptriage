import Foundation

/// The time. Tests replace it, so that they do not have to wait.
public protocol AppClock: Sendable {
    var now: Date { get }
    /// Returns when it is `date`, or throws when the task is canceled.
    func sleep(until date: Date) async throws
}

/// The clock of this device.
public struct SystemClock: AppClock {
    public init() {}

    public var now: Date { .now }

    public func sleep(until date: Date) async throws {
        // This also counts the time while the device sleeps.
        try await Task.sleep(for: .seconds(max(date.timeIntervalSinceNow, 0)), tolerance: .milliseconds(200))
    }
}
