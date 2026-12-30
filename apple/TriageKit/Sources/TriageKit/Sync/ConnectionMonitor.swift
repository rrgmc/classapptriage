import Foundation
import Network

/// Says whether the device has a connection.
public protocol ConnectionMonitor: Sendable {
    /// The current state, and then each change.
    func states() -> AsyncStream<Bool>
}

/// Watches the network of this device.
public struct NetworkConnectionMonitor: ConnectionMonitor {
    public init() {}

    public func states() -> AsyncStream<Bool> {
        let (stream, continuation) = AsyncStream.makeStream(of: Bool.self)
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { continuation.yield($0.status == .satisfied) }
        continuation.onTermination = { _ in monitor.cancel() }
        monitor.start(queue: DispatchQueue(label: "com.rrgmc.classapptriage.connection"))
        return stream
    }
}
