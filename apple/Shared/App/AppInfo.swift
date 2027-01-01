import Foundation

extension LocalizedStringResource.App {
    /// The name of the app, from the texts of the Info.plist, so that the name is in one catalog only.
    /// It is the long one: the name under the icon of an iPhone is shorter.
    static var appName: LocalizedStringResource { LocalizedStringResource("CFBundleName", table: "InfoPlist") }
}

extension AppModel {
    /// The language of the server's messages, which follows the language of the app.
    static var serverLanguage: String {
        Bundle.main.preferredLocalizations.first?.hasPrefix("pt") == true ? "pt" : "en"
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
}
