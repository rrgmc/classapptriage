import SwiftUI
import TriageKit

// The place for the polls of milestone M4. The view is already part of the reading pane. Until
// `isAvailable` is true, a notice there points to the ClassApp app instead.

enum PollsFeature {
    static let isAvailable = false
}

/// The polls of the open message.
struct PollsSection: View {
    let window: MainWindowModel
    let message: ListedMessage
    var body: some View { EmptyView() }
}
