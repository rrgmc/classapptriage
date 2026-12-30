#if DEBUG
    import Foundation
    import TriageKit
    import os

    /// A clock that stands still until somebody moves it, for tests.
    public final class InventedClock: AppClock {
        private struct Sleeper {
            var date: Date
            var continuation: CheckedContinuation<Void, any Error>
        }

        private struct State {
            var now: Date
            var sleepers: [UUID: Sleeper] = [:]
        }

        private let state: OSAllocatedUnfairLock<State>

        public init(now: Date = Date(timeIntervalSinceReferenceDate: 800_000_000)) {
            state = OSAllocatedUnfairLock(initialState: State(now: now))
        }

        public var now: Date { state.withLock { $0.now } }

        /// In how many seconds the next sleeper wakes up, or nil when nobody sleeps.
        public var nextWakeUp: TimeInterval? {
            state.withLock { state in state.sleepers.values.map(\.date).min()?.timeIntervalSince(state.now) }
        }

        /// Moves the time forward and wakes up everybody whose time has come.
        public func advance(by seconds: TimeInterval) {
            let awake = state.withLock { state in
                state.now += seconds
                let ids = state.sleepers.filter { $0.value.date <= state.now }.map(\.key)
                return ids.compactMap { state.sleepers.removeValue(forKey: $0) }
            }
            for sleeper in awake { sleeper.continuation.resume() }
        }

        public func sleep(until date: Date) async throws {
            let id = UUID()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    let isOver = state.withLock { state in
                        if date <= state.now || Task.isCancelled { return true }
                        state.sleepers[id] = Sleeper(date: date, continuation: continuation)
                        return false
                    }
                    if isOver { continuation.resume() }
                }
                try Task.checkCancellation()
            } onCancel: {
                state.withLock { $0.sleepers.removeValue(forKey: id) }?.continuation.resume(throwing: CancellationError())
            }
        }
    }
#endif
