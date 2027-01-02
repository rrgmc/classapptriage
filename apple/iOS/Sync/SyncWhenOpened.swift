import SwiftUI
import TriageKit

/// Checks for messages when the person comes back to the app. The first check is part of its start.
struct SyncWhenOpened: ViewModifier {
    let sync: SyncController
    @Environment(\.scenePhase) private var phase
    @State private var wasInBackground = false

    func body(content: Content) -> some View {
        content.onChange(of: phase) {
            switch phase {
            case .background: wasInBackground = true
            case .active where wasInBackground:
                wasInBackground = false
                sync.sync()
            default: break
            }
        }
    }
}
