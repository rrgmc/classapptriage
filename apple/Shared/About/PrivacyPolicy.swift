import Foundation

/// The web page with the privacy policy, in the language of the app.
enum PrivacyPolicy {
    static var url: URL { URL(string: String(localized: .About.privacyPolicyAddress))! }
}
