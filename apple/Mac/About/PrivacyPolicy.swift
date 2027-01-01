import SwiftUI

/// The web page with the privacy policy, in the language of the app.
enum PrivacyPolicy {
    static var url: URL { URL(string: String(localized: .About.privacyPolicyAddress))! }
}

/// The items of the Help menu about the app itself.
struct AboutHelpMenuItems: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Link(destination: PrivacyPolicy.url) { Text(.About.privacyPolicy) }
        Button(.About.licenses) { openWindow(id: LicensesWindow.id) }
    }
}
