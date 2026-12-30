/// How waiting changes are sent: what is left out, and what goes into one request.
struct ChangePlan {
    /// Changes of the same kind in one inbox, for one request.
    struct Batch: Equatable {
        var inboxID: Int
        var kind: ChangeKind
        var changes: [PendingChange]
    }

    /// The most messages that the web app sends in one request.
    static let batchSize = 50

    private(set) var batches: [Batch] = []
    /// A read or unread that a later one of the same message replaces.
    private(set) var superseded: [PendingChange.ID] = []

    /// The changes of a message keep their order. Those of different messages do not depend on each
    /// other, so a change may join an earlier batch.
    init(_ changes: [PendingChange]) {
        let changes = changes.sorted { $0.id < $1.id }
        var last: [MessageKey: PendingChange.ID] = [:]
        for change in changes where change.kind != .deleted { last[change.message] = change.id }

        var lastBatch: [MessageKey: Int] = [:]
        for change in changes {
            if change.kind != .deleted, last[change.message] != change.id {
                superseded.append(change.id)
                continue
            }
            let match = batches.lastIndex {
                $0.inboxID == change.message.inboxID && $0.kind == change.kind && $0.changes.count < Self.batchSize
            }
            if let match, match >= lastBatch[change.message, default: 0] {
                batches[match].changes.append(change)
                lastBatch[change.message] = match
            } else {
                batches.append(Batch(inboxID: change.message.inboxID, kind: change.kind, changes: [change]))
                lastBatch[change.message] = batches.count - 1
            }
        }
    }
}
