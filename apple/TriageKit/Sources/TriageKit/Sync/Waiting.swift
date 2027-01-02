/// Does `work`. When the caller is canceled, this cancels `work` too, and throws without waiting for its end.
public func withoutWaitingWhenCanceled(_ work: @escaping @Sendable () async throws -> Void) async throws {
    let (ends, continuation) = AsyncStream.makeStream(of: Result<Void, any Error>.self)
    let task = Task {
        do {
            try await work()
            continuation.yield(.success(()))
        } catch {
            continuation.yield(.failure(error))
        }
    }
    defer { task.cancel() }
    for await end in ends { return try end.get() }
    throw CancellationError()
}
