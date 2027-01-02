import SwiftUI

/// The items of the Help menu about the app itself.
struct AboutHelpMenuItems: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Link(destination: PrivacyPolicy.url) { Text(.About.privacyPolicy) }
        Button(.About.licenses) { openWindow(id: LicensesWindow.id) }
    }
}
