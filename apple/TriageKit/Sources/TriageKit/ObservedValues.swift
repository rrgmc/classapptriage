import Observation

/// The value that `read` returns, now and after each change of something observable that it read.
///
/// Like `Observations`, which needs iOS 26. Several changes at once give one value.
@MainActor
public func observedValues<Value: Sendable>(_ read: @escaping @MainActor () -> Value) -> AsyncStream<Value> {
    let (values, continuation) = AsyncStream.makeStream(of: Value.self, bufferingPolicy: .bufferingNewest(1))
    sendValues(read, to: continuation)
    return values
}

@MainActor
private func sendValues<Value: Sendable>(
    _ read: @escaping @MainActor () -> Value, to continuation: AsyncStream<Value>.Continuation
) {
    let value = withObservationTracking(read) {
        // This comes just before the change, so the new value is there in the next step.
        Task { @MainActor in sendValues(read, to: continuation) }
    }
    // Nobody listens anymore: it does not follow the next change.
    if case .terminated = continuation.yield(value) { return }
}
