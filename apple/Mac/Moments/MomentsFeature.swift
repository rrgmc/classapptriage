import SwiftUI
import TriageKit

// The place for the moments of milestone M4. The types below are already connected to the rest of the
// app. Until `isAvailable` is true, no mailbox leads here.

enum MomentsFeature {
    /// Whether the sidebar and the Mailbox menu offer the moments.
    static let isAvailable = false
}

/// The middle column for the moments of an inbox.
struct MomentsList: View {
    let window: MainWindowModel
    var body: some View { EmptyView() }
}

/// The right column for the selected moment.
struct MomentReader: View {
    let window: MainWindowModel
    var body: some View { EmptyView() }
}
