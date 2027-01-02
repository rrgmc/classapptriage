import SwiftUI

/// Tells the app when the person opens it, leaves it and comes back.
struct SyncWhenOpened: ViewModifier {
    let app: AppModel
    @Environment(\.scenePhase) private var phase
    /// Also true at first: iOS can connect the screen while the app stays in the background.
    @State private var isAway = true

    func body(content: Content) -> some View {
        content.onChange(of: phase, initial: true) {
            switch phase {
            case .background where !isAway:
                isAway = true
                app.personLeft()
            case .active where isAway:
                isAway = false
                app.personCame()
            default: break
            }
        }
    }
}
