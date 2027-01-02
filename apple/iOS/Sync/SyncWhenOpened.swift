import SwiftUI
import TriageKit

/// Checks for messages when the person comes back to the app, and sends the last changes when they leave. The first
/// check is part of its start.
struct SyncWhenOpened: ViewModifier {
    let app: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var wasInBackground = false

    func body(content: Content) -> some View {
        content.onChange(of: phase) {
            switch phase {
            case .background:
                wasInBackground = true
                app.sendAfterLeaving.personLeft()
            case .active where wasInBackground:
                wasInBackground = false
                app.sendAfterLeaving.personCameBack()
                app.services.sync.sync()
            default: break
            }
        }
    }
}
